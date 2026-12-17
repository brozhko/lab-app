const express = require('express');
const { Pool } = require('pg');
const Redis = require('ioredis');

const app = express();
const port = process.env.PORT || 3000;

app.use(express.json());

const useSsl =
  process.env.DB_SSL === 'true' ||
  (process.env.DATABASE_URL && process.env.DATABASE_URL.includes('postgres.database.azure.com'));

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: useSsl ? { rejectUnauthorized: false } : false,
  max: 20,
});

const cacheTtlSeconds = Number.parseInt(process.env.CACHE_TTL_SECONDS || '45', 10);
const cacheEnabled = process.env.CACHE_ENABLED !== 'false';
const redisUrl = process.env.REDIS_URL || 'redis://redis:6379';

const redis = new Redis(redisUrl, {
  lazyConnect: true,
  maxRetriesPerRequest: 1,
  enableOfflineQueue: false,
  retryStrategy: (times) => Math.min(times * 500, 5000),
});

redis.on('error', (err) => {
  console.error('Redis error:', err.message);
});

const cacheStats = {
  hits: 0,
  misses: 0,
  bypasses: 0,
  dbQueries: 0,
};

const POSTS_LIST_CACHE_KEY = 'posts:list:v1';

async function initDb(retries = 10, delayMs = 2000) {
  for (let attempt = 1; attempt <= retries; attempt++) {
    try {
      await pool.query(`
        CREATE TABLE IF NOT EXISTS users (
          id SERIAL PRIMARY KEY,
          name VARCHAR(100) NOT NULL,
          email VARCHAR(150) NOT NULL,
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        )
      `);

      await pool.query(`
        CREATE TABLE IF NOT EXISTS posts (
          id SERIAL PRIMARY KEY,
          author_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
          title VARCHAR(200) NOT NULL,
          content TEXT NOT NULL,
          created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
        )
      `);

      await pool.query(`
        CREATE INDEX IF NOT EXISTS idx_posts_created_at_desc ON posts (id DESC)
      `);

      const existingUsers = await pool.query('SELECT COUNT(*)::int AS cnt FROM users');
      if (existingUsers.rows[0].cnt === 0) {
        await pool.query(`
          INSERT INTO users (name, email)
          VALUES
            ('Pavlo Brozhko', 'pavlo@example.com'),
            ('Olena Koval', 'olena@example.com'),
            ('Taras Melnyk', 'taras@example.com')
        `);
      }

      const existingPosts = await pool.query('SELECT COUNT(*)::int AS cnt FROM posts');
      if (existingPosts.rows[0].cnt === 0) {
        const authorsRes = await pool.query('SELECT id FROM users ORDER BY id ASC LIMIT 3');
        const authorIds = authorsRes.rows.map((r) => r.id);
        const seedPosts = [];
        for (let i = 1; i <= 15; i++) {
          const authorId = authorIds[(i - 1) % authorIds.length];
          seedPosts.push(
            `(${authorId}, 'Cloud architecture note #${i}', 'Sample post body number ${i} stored in PostgreSQL for load testing and caching.')`
          );
        }
        await pool.query(
          `INSERT INTO posts (author_id, title, content) VALUES ${seedPosts.join(',')}`
        );
      }

      console.log('Database initialized');
      return;
    } catch (err) {
      console.error(`DB init attempt ${attempt}/${retries} failed:`, err.message);
      if (attempt === retries) throw err;
      await new Promise((resolve) => setTimeout(resolve, delayMs));
    }
  }
}

async function initRedis() {
  if (!cacheEnabled) {
    console.log('Cache is disabled (CACHE_ENABLED=false)');
    return;
  }
  try {
    await redis.connect();
    console.log('Redis connected');
  } catch (err) {
    console.error('Initial Redis connect failed (will retry lazily):', err.message);
  }
}

app.get('/', (req, res) => {
  res.json({
    service: 'cloud-lab-1-api',
    status: 'running',
    version: process.env.APP_VERSION || 'local',
    cache_enabled: cacheEnabled,
    cache_ttl_seconds: cacheTtlSeconds,
  });
});

app.get('/health', async (req, res) => {
  try {
    await pool.query('SELECT 1');
    res.status(200).json({
      status: 'ok',
      db: 'connected',
      redis: redis.status,
      cache_enabled: cacheEnabled,
    });
  } catch (err) {
    res.status(503).json({ status: 'error', db: 'disconnected', error: err.message });
  }
});

app.get('/api/cache/stats', async (req, res) => {
  const totalReads = cacheStats.hits + cacheStats.misses + cacheStats.bypasses;
  const hitRate =
    cacheStats.hits + cacheStats.misses > 0
      ? Number(((cacheStats.hits / (cacheStats.hits + cacheStats.misses)) * 100).toFixed(2))
      : 0;
  let pgStats = null;
  try {
    const dbRes = await pool.query(
      'SELECT xact_commit, tup_returned, tup_fetched, blks_hit, blks_read FROM pg_stat_database WHERE datname = current_database()'
    );
    pgStats = dbRes.rows[0] || null;
  } catch (err) {
    pgStats = { error: err.message };
  }
  res.json({
    cache_enabled: cacheEnabled,
    ttl_seconds: cacheTtlSeconds,
    redis_status: redis.status,
    instance_hits: cacheStats.hits,
    instance_misses: cacheStats.misses,
    instance_bypasses: cacheStats.bypasses,
    instance_db_queries: cacheStats.dbQueries,
    total_list_reads: totalReads,
    hit_rate_percent: hitRate,
    pg_stat_database: pgStats,
  });
});

app.post('/api/cache/reset', async (req, res) => {
  cacheStats.hits = 0;
  cacheStats.misses = 0;
  cacheStats.bypasses = 0;
  cacheStats.dbQueries = 0;
  if (redis.status === 'ready') {
    try {
      await redis.del(POSTS_LIST_CACHE_KEY);
    } catch (err) {
      console.error('Redis del error:', err.message);
    }
  }
  res.json({ status: 'reset' });
});

app.get('/api/users', async (req, res) => {
  try {
    cacheStats.dbQueries += 1;
    const result = await pool.query(
      'SELECT id, name, email, created_at FROM users ORDER BY id DESC'
    );
    res.json({
      status: 'success',
      count: result.rowCount,
      users: result.rows,
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/users/:id', async (req, res) => {
  const id = Number.parseInt(req.params.id, 10);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid user id' });
  }

  try {
    cacheStats.dbQueries += 1;
    const result = await pool.query(
      'SELECT id, name, email, created_at FROM users WHERE id = $1',
      [id]
    );
    if (result.rowCount === 0) {
      return res.status(404).json({ error: 'User not found' });
    }
    res.json({ status: 'success', user: result.rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/api/users', async (req, res) => {
  const { name, email } = req.body || {};
  if (!name || !email) {
    return res.status(400).json({ error: 'Fields "name" and "email" are required' });
  }

  try {
    cacheStats.dbQueries += 1;
    const result = await pool.query(
      'INSERT INTO users (name, email) VALUES ($1, $2) RETURNING id, name, email, created_at',
      [String(name).trim(), String(email).trim()]
    );
    res.status(201).json({
      status: 'created',
      user: result.rows[0],
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.delete('/api/users/:id', async (req, res) => {
  const id = Number.parseInt(req.params.id, 10);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid user id' });
  }

  try {
    cacheStats.dbQueries += 1;
    const result = await pool.query('DELETE FROM users WHERE id = $1 RETURNING id', [id]);
    if (result.rowCount === 0) {
      return res.status(404).json({ error: 'User not found' });
    }
    res.json({ status: 'deleted', id: result.rows[0].id });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.get('/api/posts', async (req, res) => {
  if (cacheEnabled && redis.status === 'ready') {
    try {
      const cached = await redis.get(POSTS_LIST_CACHE_KEY);
      if (cached) {
        cacheStats.hits += 1;
        res.set('X-Cache', 'HIT');
        res.set('Content-Type', 'application/json; charset=utf-8');
        return res.status(200).send(cached);
      }
    } catch (err) {
      console.error('Redis get error:', err.message);
    }
  }

  try {
    cacheStats.dbQueries += 1;
    const result = await pool.query(`
      SELECT
        p.id,
        p.author_id,
        u.name AS author_name,
        u.email AS author_email,
        p.title,
        p.content,
        p.created_at
      FROM posts p
      JOIN users u ON u.id = p.author_id
      ORDER BY p.id DESC
      LIMIT 50
    `);

    const payload = JSON.stringify({
      status: 'success',
      count: result.rowCount,
      posts: result.rows,
    });

    if (cacheEnabled && redis.status === 'ready') {
      cacheStats.misses += 1;
      res.set('X-Cache', 'MISS');
      try {
        await redis.set(POSTS_LIST_CACHE_KEY, payload, 'EX', cacheTtlSeconds);
      } catch (err) {
        console.error('Redis set error:', err.message);
      }
    } else {
      cacheStats.bypasses += 1;
      res.set('X-Cache', 'BYPASS');
    }

    res.set('Content-Type', 'application/json; charset=utf-8');
    return res.status(200).send(payload);
  } catch (err) {
    return res.status(500).json({ error: err.message });
  }
});

app.get('/api/posts/:id', async (req, res) => {
  const id = Number.parseInt(req.params.id, 10);
  if (!Number.isInteger(id) || id <= 0) {
    return res.status(400).json({ error: 'Invalid post id' });
  }

  try {
    cacheStats.dbQueries += 1;
    const result = await pool.query(
      `
      SELECT
        p.id,
        p.author_id,
        u.name AS author_name,
        u.email AS author_email,
        p.title,
        p.content,
        p.created_at
      FROM posts p
      JOIN users u ON u.id = p.author_id
      WHERE p.id = $1
    `,
      [id]
    );
    if (result.rowCount === 0) {
      return res.status(404).json({ error: 'Post not found' });
    }
    res.json({ status: 'success', post: result.rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

app.post('/api/posts', async (req, res) => {
  const { author_id, title, content } = req.body || {};
  const parsedAuthorId = Number.parseInt(author_id, 10);
  if (!Number.isInteger(parsedAuthorId) || parsedAuthorId <= 0 || !title || !content) {
    return res.status(400).json({
      error: 'Fields "author_id", "title", and "content" are required',
    });
  }

  try {
    cacheStats.dbQueries += 1;
    const result = await pool.query(
      `
      INSERT INTO posts (author_id, title, content)
      VALUES ($1, $2, $3)
      RETURNING id, author_id, title, content, created_at
    `,
      [parsedAuthorId, String(title).trim(), String(content).trim()]
    );
    res.status(201).json({
      status: 'created',
      post: result.rows[0],
    });
  } catch (err) {
    if (err.code === '23503') {
      return res.status(400).json({ error: 'Author does not exist' });
    }
    res.status(500).json({ error: err.message });
  }
});

Promise.all([initDb(), initRedis()])
  .then(() => {
    app.listen(port, '0.0.0.0', () => {
      console.log(`App running on port ${port}`);
    });
  })
  .catch((err) => {
    console.error('Failed to initialize application:', err);
    process.exit(1);
  });
