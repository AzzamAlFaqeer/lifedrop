import pg from 'pg';

// Thin wrapper so routes depend on a { query, end } interface. Tests swap in
// pg-mem through the same shape.
export function createDb(config) {
  const pool = new pg.Pool({ connectionString: config.databaseUrl });
  return {
    query: (text, params) => pool.query(text, params),
    end: () => pool.end(),
  };
}
