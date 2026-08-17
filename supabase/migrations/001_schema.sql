-- ============================================================
-- IMPOLAR - Migración 001: Schema Completo
-- ============================================================

-- Extensiones necesarias
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";  -- Para búsqueda fuzzy
CREATE EXTENSION IF NOT EXISTS "unaccent"; -- Para búsqueda sin acentos

-- ============================================================
-- ENUMS
-- ============================================================

CREATE TYPE user_role AS ENUM (
  'super_admin',
  'admin',
  'sales',
  'warehouse',
  'customer'
);

CREATE TYPE customer_type AS ENUM (
  'visitor',
  'customer',
  'wholesale',
  'distributor',
  'special'
);

CREATE TYPE product_status AS ENUM (
  'active',
  'inactive',
  'archived',
  'draft'
);

CREATE TYPE stock_status AS ENUM (
  'available',
  'low_stock',
  'out_of_stock'
);

CREATE TYPE order_status AS ENUM (
  'draft',
  'received',
  'reviewing',
  'confirmed',
  'preparing',
  'ready',
  'shipped',
  'completed',
  'cancelled'
);

CREATE TYPE inventory_movement_type AS ENUM (
  'entrada',
  'salida',
  'reserva',
  'liberacion',
  'correccion'
);

CREATE TYPE notification_type AS ENUM (
  'new_order',
  'order_status_change',
  'low_stock',
  'out_of_stock',
  'import_complete',
  'import_error',
  'stock_replenished'
);

-- ============================================================
-- PERFILES DE USUARIO
-- ============================================================

CREATE TABLE profiles (
  id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id         UUID UNIQUE NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name       TEXT,
  phone           TEXT,
  company         TEXT,
  cuit            TEXT,
  address         TEXT,
  city            TEXT,
  province        TEXT,
  role            user_role NOT NULL DEFAULT 'customer',
  customer_type   customer_type NOT NULL DEFAULT 'customer',
  price_list_id   UUID,  -- FK added after price_lists table
  notes           TEXT,
  is_active       BOOLEAN NOT NULL DEFAULT TRUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- CONFIGURACIÓN GENERAL
-- ============================================================

CREATE TABLE settings (
  id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  key         TEXT UNIQUE NOT NULL,
  value       TEXT,
  updated_by  UUID REFERENCES auth.users(id),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Valores iniciales de configuración
INSERT INTO settings (key, value) VALUES
  ('app_name', 'IMPOLAR'),
  ('app_tagline', 'Miles de productos. Un solo lugar.'),
  ('whatsapp_number', '5493804678527'),
  ('whatsapp_message_template', 'PEDIDO IMPOLAR #{order_number}\n\nCliente: {customer_name}\n\nProductos:\n{items}\n\nTotal estimado: USD {total}'),
  ('currency', 'USD'),
  ('currency_symbol', 'USD'),
  ('low_stock_threshold', '5'),
  ('products_per_page', '40'),
  ('new_product_days', '30'),
  ('contact_email', ''),
  ('contact_phone', ''),
  ('show_out_of_stock', 'true'),
  ('logo_url', ''),
  ('favicon_url', '');

-- ============================================================
-- MARCAS
-- ============================================================

CREATE TABLE brands (
  id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name         TEXT UNIQUE NOT NULL,
  slug         TEXT UNIQUE NOT NULL,
  logo_url     TEXT,
  description  TEXT,
  is_active    BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order   INTEGER NOT NULL DEFAULT 0,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- CATEGORÍAS (jerárquicas)
-- ============================================================

CREATE TABLE categories (
  id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name         TEXT NOT NULL,
  slug         TEXT UNIQUE NOT NULL,
  parent_id    UUID REFERENCES categories(id) ON DELETE SET NULL,
  level        INTEGER NOT NULL DEFAULT 0,
  icon         TEXT,
  image_url    TEXT,
  description  TEXT,
  sort_order   INTEGER NOT NULL DEFAULT 0,
  is_active    BOOLEAN NOT NULL DEFAULT TRUE,
  -- SEO
  seo_title       TEXT,
  seo_description TEXT,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- LISTA DE PRECIOS
-- ============================================================

CREATE TABLE price_lists (
  id             UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  name           TEXT UNIQUE NOT NULL,
  description    TEXT,
  customer_type  customer_type,
  is_default     BOOLEAN NOT NULL DEFAULT FALSE,
  is_active      BOOLEAN NOT NULL DEFAULT TRUE,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Lista de precios por defecto
INSERT INTO price_lists (name, description, is_default, is_active) VALUES
  ('Lista General', 'Precios para el público general', TRUE, TRUE),
  ('Lista Mayorista', 'Precios para mayoristas', FALSE, TRUE),
  ('Lista Distribuidor', 'Precios para distribuidores', FALSE, TRUE);

-- Ahora podemos agregar la FK de profiles
ALTER TABLE profiles ADD CONSTRAINT fk_profiles_price_list
  FOREIGN KEY (price_list_id) REFERENCES price_lists(id);

-- ============================================================
-- PRODUCTOS
-- ============================================================

CREATE TABLE products (
  id               UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  code             TEXT UNIQUE,               -- Código interno IMPOLAR (IMP-XXXXX)
  sku              TEXT UNIQUE,               -- SKU del proveedor
  barcode          TEXT,                      -- EAN / UPC
  name             TEXT NOT NULL,
  slug             TEXT UNIQUE NOT NULL,
  brand_id         UUID REFERENCES brands(id) ON DELETE SET NULL,
  category_id      UUID REFERENCES categories(id) ON DELETE SET NULL,
  description      TEXT,
  short_description TEXT,
  status           product_status NOT NULL DEFAULT 'active',
  is_featured      BOOLEAN NOT NULL DEFAULT FALSE,
  is_new           BOOLEAN NOT NULL DEFAULT TRUE,
  new_until        DATE,
  tags             TEXT[] DEFAULT '{}',
  -- SEO
  seo_title        TEXT,
  seo_description  TEXT,
  og_image_url     TEXT,
  -- Timestamps
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Vector de búsqueda full-text (español)
-- Incluye: nombre (A), código (A), SKU (A), descripción (C)
ALTER TABLE products ADD COLUMN search_vector tsvector
  GENERATED ALWAYS AS (
    setweight(to_tsvector('spanish', unaccent(coalesce(name, ''))), 'A') ||
    setweight(to_tsvector('simple', coalesce(code, '')), 'A') ||
    setweight(to_tsvector('simple', coalesce(sku, '')), 'A') ||
    setweight(to_tsvector('simple', coalesce(barcode, '')), 'A') ||
    setweight(to_tsvector('spanish', unaccent(coalesce(description, ''))), 'C')
  ) STORED;

-- ============================================================
-- ATRIBUTOS DE PRODUCTO (ej: color, capacidad, etc.)
-- ============================================================

CREATE TABLE product_attributes (
  id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  product_id  UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  key         TEXT NOT NULL,   -- ej: "Color", "Capacidad", "Conectividad"
  value       TEXT NOT NULL,   -- ej: "Negro", "256GB", "Bluetooth 5.0"
  sort_order  INTEGER NOT NULL DEFAULT 0
);

-- ============================================================
-- VARIANTES DE PRODUCTO
-- ============================================================

CREATE TABLE product_variants (
  id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  product_id  UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  name        TEXT NOT NULL,       -- ej: "Negro 128GB"
  sku         TEXT UNIQUE,
  attributes  JSONB DEFAULT '{}',  -- ej: {"color": "Negro", "capacidad": "128GB"}
  is_default  BOOLEAN NOT NULL DEFAULT FALSE,
  is_active   BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order  INTEGER NOT NULL DEFAULT 0,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- IMÁGENES DE PRODUCTO
-- ============================================================

CREATE TABLE product_images (
  id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  product_id  UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  variant_id  UUID REFERENCES product_variants(id) ON DELETE SET NULL,
  url         TEXT NOT NULL,
  alt         TEXT,
  sort_order  INTEGER NOT NULL DEFAULT 0,
  is_primary  BOOLEAN NOT NULL DEFAULT FALSE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- INVENTARIO
-- ============================================================

CREATE TABLE inventory (
  id               UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  product_id       UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  variant_id       UUID REFERENCES product_variants(id) ON DELETE CASCADE,
  stock_total      INTEGER NOT NULL DEFAULT 0,
  stock_reserved   INTEGER NOT NULL DEFAULT 0,
  stock_available  INTEGER GENERATED ALWAYS AS (stock_total - stock_reserved) STORED,
  stock_min        INTEGER NOT NULL DEFAULT 5,
  status           stock_status NOT NULL DEFAULT 'out_of_stock',
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(product_id, variant_id)
);

-- Función para actualizar automáticamente el estado del stock
CREATE OR REPLACE FUNCTION update_stock_status()
RETURNS TRIGGER AS $$
DECLARE
  threshold INTEGER;
BEGIN
  SELECT value::INTEGER INTO threshold FROM settings WHERE key = 'low_stock_threshold';
  IF threshold IS NULL THEN threshold := 5; END IF;

  IF NEW.stock_available <= 0 THEN
    NEW.status := 'out_of_stock';
  ELSIF NEW.stock_available <= NEW.stock_min THEN
    NEW.status := 'low_stock';
  ELSE
    NEW.status := 'available';
  END IF;

  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_stock_status
  BEFORE INSERT OR UPDATE ON inventory
  FOR EACH ROW EXECUTE FUNCTION update_stock_status();

-- ============================================================
-- MOVIMIENTOS DE INVENTARIO
-- ============================================================

CREATE TABLE inventory_movements (
  id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  inventory_id UUID NOT NULL REFERENCES inventory(id) ON DELETE CASCADE,
  type         inventory_movement_type NOT NULL,
  quantity     INTEGER NOT NULL,
  user_id      UUID REFERENCES auth.users(id),
  reason       TEXT,
  reference    TEXT,  -- Número de pedido u otro ref.
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- PRECIOS POR LISTA
-- ============================================================

CREATE TABLE product_prices (
  id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  product_id    UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  variant_id    UUID REFERENCES product_variants(id) ON DELETE CASCADE,
  price_list_id UUID NOT NULL REFERENCES price_lists(id) ON DELETE CASCADE,
  price         NUMERIC(12, 2) NOT NULL,
  min_quantity  INTEGER NOT NULL DEFAULT 1,
  max_quantity  INTEGER,  -- NULL = sin límite superior
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  UNIQUE(product_id, variant_id, price_list_id, min_quantity)
);

-- ============================================================
-- OFERTAS
-- ============================================================

CREATE TABLE offers (
  id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  product_id    UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  variant_id    UUID REFERENCES product_variants(id) ON DELETE CASCADE,
  discount_pct  NUMERIC(5, 2),   -- Porcentaje de descuento
  promo_price   NUMERIC(12, 2),  -- Precio promocional directo
  starts_at     TIMESTAMPTZ,
  ends_at       TIMESTAMPTZ,
  max_quantity  INTEGER,          -- Cantidad limitada (NULL = sin límite)
  badge         TEXT,             -- ej: "OFERTA", "HOT", "2x1"
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- PEDIDOS
-- ============================================================

-- Secuencia para números de pedido
CREATE SEQUENCE order_number_seq START WITH 1 INCREMENT BY 1;

CREATE TABLE orders (
  id                UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  order_number      TEXT UNIQUE NOT NULL DEFAULT 'IMP-' || LPAD(nextval('order_number_seq')::TEXT, 6, '0'),
  customer_id       UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  -- Snapshot del cliente en el momento del pedido
  snapshot_customer JSONB DEFAULT '{}',
  status            order_status NOT NULL DEFAULT 'draft',
  total             NUMERIC(12, 2),
  currency          TEXT NOT NULL DEFAULT 'USD',
  notes             TEXT,
  internal_notes    TEXT,
  contact_name      TEXT,
  contact_phone     TEXT,
  contact_email     TEXT,
  sent_via          TEXT,    -- 'whatsapp', 'email', 'form', 'admin'
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE order_items (
  id               UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  order_id         UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  product_id       UUID REFERENCES products(id) ON DELETE SET NULL,
  variant_id       UUID REFERENCES product_variants(id) ON DELETE SET NULL,
  quantity         INTEGER NOT NULL DEFAULT 1,
  unit_price       NUMERIC(12, 2) NOT NULL,
  subtotal         NUMERIC(12, 2) GENERATED ALWAYS AS (quantity * unit_price) STORED,
  -- Snapshot del producto en el momento del pedido
  snapshot_product JSONB NOT NULL DEFAULT '{}'
);

-- ============================================================
-- FAVORITOS Y LISTAS
-- ============================================================

CREATE TABLE favorites (
  id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  product_id  UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(user_id, product_id)
);

CREATE TABLE lists (
  id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name        TEXT NOT NULL,
  description TEXT,
  is_public   BOOLEAN NOT NULL DEFAULT FALSE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE list_items (
  id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  list_id     UUID NOT NULL REFERENCES lists(id) ON DELETE CASCADE,
  product_id  UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  variant_id  UUID REFERENCES product_variants(id) ON DELETE SET NULL,
  quantity    INTEGER NOT NULL DEFAULT 1,
  notes       TEXT,
  added_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(list_id, product_id, variant_id)
);

-- ============================================================
-- ALERTAS DE STOCK
-- ============================================================

CREATE TABLE stock_alerts (
  id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  product_id   UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  variant_id   UUID REFERENCES product_variants(id) ON DELETE SET NULL,
  user_id      UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  notified_at  TIMESTAMPTZ,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(product_id, variant_id, user_id)
);

-- ============================================================
-- ANALYTICS
-- ============================================================

CREATE TABLE search_logs (
  id             UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  query          TEXT NOT NULL,
  results_count  INTEGER NOT NULL DEFAULT 0,
  user_id        UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  session_id     TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE search_no_results (
  id           UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  query        TEXT UNIQUE NOT NULL,
  count        INTEGER NOT NULL DEFAULT 1,
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE product_views (
  id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  product_id  UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  user_id     UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  session_id  TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- NOTIFICACIONES
-- ============================================================

CREATE TABLE notifications (
  id         UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  type       notification_type NOT NULL,
  title      TEXT NOT NULL,
  body       TEXT,
  data       JSONB DEFAULT '{}',
  is_read    BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- AUDITORÍA
-- ============================================================

CREATE TABLE audit_logs (
  id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  user_id     UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  action      TEXT NOT NULL,       -- ej: 'UPDATE', 'CREATE', 'DELETE'
  table_name  TEXT NOT NULL,
  record_id   TEXT,
  old_value   JSONB,
  new_value   JSONB,
  description TEXT,
  ip_address  TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================
-- ÍNDICES
-- ============================================================

-- Búsqueda FTS
CREATE INDEX idx_products_search_vector ON products USING GIN(search_vector);

-- Trigram para búsqueda fuzzy por nombre
CREATE INDEX idx_products_name_trgm ON products USING GIN(name gin_trgm_ops);
CREATE INDEX idx_products_code_trgm ON products USING GIN(code gin_trgm_ops);

-- Filtros frecuentes de productos
CREATE INDEX idx_products_brand_id ON products(brand_id);
CREATE INDEX idx_products_category_id ON products(category_id);
CREATE INDEX idx_products_status ON products(status);
CREATE INDEX idx_products_is_featured ON products(is_featured) WHERE is_featured = TRUE;
CREATE INDEX idx_products_is_new ON products(is_new) WHERE is_new = TRUE;
CREATE INDEX idx_products_created_at ON products(created_at DESC);
CREATE INDEX idx_products_slug ON products(slug);

-- Inventario
CREATE INDEX idx_inventory_product_id ON inventory(product_id);
CREATE INDEX idx_inventory_status ON inventory(status);

-- Pedidos
CREATE INDEX idx_orders_customer_id ON orders(customer_id);
CREATE INDEX idx_orders_status ON orders(status);
CREATE INDEX idx_orders_created_at ON orders(created_at DESC);
CREATE INDEX idx_order_items_order_id ON order_items(order_id);

-- Analytics
CREATE INDEX idx_search_logs_query ON search_logs(query);
CREATE INDEX idx_search_logs_created_at ON search_logs(created_at DESC);
CREATE INDEX idx_product_views_product_id ON product_views(product_id);

-- Favoritos
CREATE INDEX idx_favorites_user_id ON favorites(user_id);

-- Auditoría
CREATE INDEX idx_audit_logs_user_id ON audit_logs(user_id);
CREATE INDEX idx_audit_logs_table_name ON audit_logs(table_name);
CREATE INDEX idx_audit_logs_created_at ON audit_logs(created_at DESC);

-- Categorías
CREATE INDEX idx_categories_parent_id ON categories(parent_id);
CREATE INDEX idx_categories_slug ON categories(slug);

-- ============================================================
-- FUNCIÓN: Updated_at automático
-- ============================================================

CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_profiles_updated_at BEFORE UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_brands_updated_at BEFORE UPDATE ON brands
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_categories_updated_at BEFORE UPDATE ON categories
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_products_updated_at BEFORE UPDATE ON products
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_orders_updated_at BEFORE UPDATE ON orders
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();
CREATE TRIGGER trg_lists_updated_at BEFORE UPDATE ON lists
  FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ============================================================
-- FUNCIÓN: Crear perfil automáticamente al registrarse
-- ============================================================

CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (user_id, full_name, role)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', NEW.email),
    'customer'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER trg_on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- ============================================================
-- FUNCIÓN: Búsqueda de productos con ranking
-- ============================================================

CREATE OR REPLACE FUNCTION search_products(
  p_query       TEXT,
  p_category_id UUID DEFAULT NULL,
  p_brand_id    UUID DEFAULT NULL,
  p_status      stock_status DEFAULT NULL,
  p_min_price   NUMERIC DEFAULT NULL,
  p_max_price   NUMERIC DEFAULT NULL,
  p_page        INTEGER DEFAULT 1,
  p_per_page    INTEGER DEFAULT 40,
  p_order_by    TEXT DEFAULT 'relevance'
)
RETURNS TABLE (
  id              UUID,
  name            TEXT,
  slug            TEXT,
  code            TEXT,
  sku             TEXT,
  brand_name      TEXT,
  category_name   TEXT,
  primary_image   TEXT,
  stock_status    stock_status,
  stock_available INTEGER,
  base_price      NUMERIC,
  is_featured     BOOLEAN,
  is_new          BOOLEAN,
  has_offer       BOOLEAN,
  rank            REAL,
  total_count     BIGINT
) AS $$
DECLARE
  v_ts_query tsquery;
BEGIN
  -- Convertir la búsqueda a tsquery de forma segura
  IF p_query IS NOT NULL AND p_query != '' THEN
    v_ts_query := websearch_to_tsquery('spanish', unaccent(p_query));
  END IF;

  RETURN QUERY
  WITH filtered AS (
    SELECT
      p.id,
      p.name,
      p.slug,
      p.code,
      p.sku,
      b.name AS brand_name,
      c.name AS category_name,
      (SELECT url FROM product_images WHERE product_id = p.id AND is_primary = TRUE LIMIT 1) AS primary_image,
      COALESCE(inv.status, 'out_of_stock'::stock_status) AS stock_status,
      COALESCE(inv.stock_available, 0) AS stock_available,
      COALESCE((
        SELECT pp.price FROM product_prices pp
        JOIN price_lists pl ON pp.price_list_id = pl.id
        WHERE pp.product_id = p.id AND pl.is_default = TRUE AND pp.min_quantity = 1
        LIMIT 1
      ), 0) AS base_price,
      p.is_featured,
      p.is_new,
      EXISTS(
        SELECT 1 FROM offers o
        WHERE o.product_id = p.id AND o.is_active = TRUE
        AND (o.ends_at IS NULL OR o.ends_at > NOW())
      ) AS has_offer,
      CASE
        WHEN v_ts_query IS NOT NULL THEN
          ts_rank_cd(p.search_vector, v_ts_query)
        ELSE 0.0
      END AS rank,
      COUNT(*) OVER() AS total_count
    FROM products p
    LEFT JOIN brands b ON p.brand_id = b.id
    LEFT JOIN categories c ON p.category_id = c.id
    LEFT JOIN inventory inv ON inv.product_id = p.id AND inv.variant_id IS NULL
    WHERE
      p.status = 'active'
      AND (v_ts_query IS NULL OR p.search_vector @@ v_ts_query)
      AND (p_category_id IS NULL OR p.category_id = p_category_id OR EXISTS(
        SELECT 1 FROM categories sub WHERE sub.id = p.category_id AND sub.parent_id = p_category_id
      ))
      AND (p_brand_id IS NULL OR p.brand_id = p_brand_id)
      AND (p_status IS NULL OR COALESCE(inv.status, 'out_of_stock'::stock_status) = p_status)
  )
  SELECT
    f.id, f.name, f.slug, f.code, f.sku,
    f.brand_name, f.category_name, f.primary_image,
    f.stock_status, f.stock_available, f.base_price,
    f.is_featured, f.is_new, f.has_offer, f.rank, f.total_count
  FROM filtered f
  ORDER BY
    CASE WHEN p_order_by = 'relevance' THEN f.rank END DESC NULLS LAST,
    CASE WHEN p_order_by = 'price_asc' THEN f.base_price END ASC NULLS LAST,
    CASE WHEN p_order_by = 'price_desc' THEN f.base_price END DESC NULLS LAST,
    CASE WHEN p_order_by = 'newest' THEN f.id::TEXT END DESC NULLS LAST,
    f.is_featured DESC,
    f.rank DESC
  LIMIT p_per_page
  OFFSET (p_page - 1) * p_per_page;
END;
$$ LANGUAGE plpgsql STABLE;

-- ============================================================
-- FUNCIÓN: Autocompletado de búsqueda
-- ============================================================

CREATE OR REPLACE FUNCTION search_suggestions(p_query TEXT, p_limit INTEGER DEFAULT 5)
RETURNS TABLE (
  type    TEXT,
  id      UUID,
  name    TEXT,
  slug    TEXT,
  extra   TEXT
) AS $$
BEGIN
  RETURN QUERY
  -- Productos
  SELECT
    'product'::TEXT,
    p.id,
    p.name,
    p.slug,
    b.name AS extra
  FROM products p
  LEFT JOIN brands b ON p.brand_id = b.id
  WHERE p.status = 'active'
    AND (
      p.name ILIKE '%' || p_query || '%'
      OR p.code ILIKE '%' || p_query || '%'
      OR p.sku ILIKE '%' || p_query || '%'
    )
  LIMIT p_limit

  UNION ALL

  -- Marcas
  SELECT
    'brand'::TEXT,
    b.id,
    b.name,
    b.slug,
    NULL
  FROM brands b
  WHERE b.is_active = TRUE AND b.name ILIKE '%' || p_query || '%'
  LIMIT 3

  UNION ALL

  -- Categorías
  SELECT
    'category'::TEXT,
    c.id,
    c.name,
    c.slug,
    NULL
  FROM categories c
  WHERE c.is_active = TRUE AND c.name ILIKE '%' || p_query || '%'
  LIMIT 3

  UNION ALL

  -- Búsquedas populares
  SELECT
    'popular'::TEXT,
    NULL::UUID,
    sl.query,
    NULL,
    COUNT(*)::TEXT
  FROM search_logs sl
  WHERE sl.query ILIKE '%' || p_query || '%' AND sl.results_count > 0
  GROUP BY sl.query
  ORDER BY COUNT(*) DESC
  LIMIT 3;
END;
$$ LANGUAGE plpgsql STABLE;

-- ============================================================
-- FUNCIÓN: Log de búsqueda sin resultados
-- ============================================================

CREATE OR REPLACE FUNCTION log_no_result_search(p_query TEXT)
RETURNS VOID AS $$
BEGIN
  INSERT INTO search_no_results (query, count, last_seen_at)
  VALUES (p_query, 1, NOW())
  ON CONFLICT (query) DO UPDATE
    SET count = search_no_results.count + 1,
        last_seen_at = NOW();
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ============================================================
-- FUNCIÓN: Estadísticas del dashboard admin
-- ============================================================

CREATE OR REPLACE FUNCTION get_dashboard_stats()
RETURNS JSON AS $$
DECLARE
  result JSON;
BEGIN
  SELECT json_build_object(
    'products_total',     (SELECT COUNT(*) FROM products WHERE status = 'active'),
    'products_available', (SELECT COUNT(*) FROM inventory WHERE status = 'available'),
    'products_low_stock', (SELECT COUNT(*) FROM inventory WHERE status = 'low_stock'),
    'products_out',       (SELECT COUNT(*) FROM inventory WHERE status = 'out_of_stock'),
    'customers_total',    (SELECT COUNT(*) FROM profiles WHERE role = 'customer'),
    'orders_total',       (SELECT COUNT(*) FROM orders WHERE status != 'draft'),
    'orders_pending',     (SELECT COUNT(*) FROM orders WHERE status IN ('received', 'reviewing', 'confirmed')),
    'searches_today',     (SELECT COUNT(*) FROM search_logs WHERE created_at > NOW() - INTERVAL '24 hours'),
    'no_result_queries',  (SELECT COUNT(*) FROM search_no_results WHERE count > 5)
  ) INTO result;
  RETURN result;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER;
