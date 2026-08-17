-- ============================================================
-- IMPOLAR - Migración 002: Row Level Security (RLS)
-- ============================================================

-- ============================================================
-- PROFILES
-- ============================================================
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

-- Usuarios ven su propio perfil
CREATE POLICY "profiles_select_own" ON profiles
  FOR SELECT USING (auth.uid() = user_id);

-- Admins ven todos los perfiles
CREATE POLICY "profiles_select_admin" ON profiles
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin', 'sales'))
  );

-- Usuarios actualizan su propio perfil
CREATE POLICY "profiles_update_own" ON profiles
  FOR UPDATE USING (auth.uid() = user_id);

-- Admins actualizan cualquier perfil
CREATE POLICY "profiles_update_admin" ON profiles
  FOR UPDATE USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- PRODUCTS (públicos para lectura)
-- ============================================================
ALTER TABLE products ENABLE ROW LEVEL SECURITY;

-- Todos pueden ver productos activos
CREATE POLICY "products_select_active" ON products
  FOR SELECT USING (status = 'active');

-- Admins ven todos los productos
CREATE POLICY "products_select_admin" ON products
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin', 'sales', 'warehouse'))
  );

-- Solo admins crean/modifican/eliminan
CREATE POLICY "products_insert_admin" ON products
  FOR INSERT WITH CHECK (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

CREATE POLICY "products_update_admin" ON products
  FOR UPDATE USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

CREATE POLICY "products_delete_admin" ON products
  FOR DELETE USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- BRANDS (públicas para lectura)
-- ============================================================
ALTER TABLE brands ENABLE ROW LEVEL SECURITY;

CREATE POLICY "brands_select_all" ON brands
  FOR SELECT USING (is_active = TRUE);

CREATE POLICY "brands_select_admin" ON brands
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

CREATE POLICY "brands_write_admin" ON brands
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- CATEGORIES (públicas para lectura)
-- ============================================================
ALTER TABLE categories ENABLE ROW LEVEL SECURITY;

CREATE POLICY "categories_select_all" ON categories
  FOR SELECT USING (is_active = TRUE);

CREATE POLICY "categories_select_admin" ON categories
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

CREATE POLICY "categories_write_admin" ON categories
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- PRODUCT IMAGES (públicas para lectura)
-- ============================================================
ALTER TABLE product_images ENABLE ROW LEVEL SECURITY;

CREATE POLICY "product_images_select_all" ON product_images
  FOR SELECT USING (TRUE);

CREATE POLICY "product_images_write_admin" ON product_images
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- PRODUCT ATTRIBUTES (públicos para lectura)
-- ============================================================
ALTER TABLE product_attributes ENABLE ROW LEVEL SECURITY;

CREATE POLICY "product_attributes_select_all" ON product_attributes
  FOR SELECT USING (TRUE);

CREATE POLICY "product_attributes_write_admin" ON product_attributes
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- PRODUCT VARIANTS (públicas para lectura)
-- ============================================================
ALTER TABLE product_variants ENABLE ROW LEVEL SECURITY;

CREATE POLICY "product_variants_select_all" ON product_variants
  FOR SELECT USING (is_active = TRUE);

CREATE POLICY "product_variants_select_admin" ON product_variants
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin', 'warehouse'))
  );

CREATE POLICY "product_variants_write_admin" ON product_variants
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- INVENTORY (lectura pública para estado de stock)
-- ============================================================
ALTER TABLE inventory ENABLE ROW LEVEL SECURITY;

-- Todos pueden ver estado de stock (no cantidad exacta - se filtra en la query)
CREATE POLICY "inventory_select_all" ON inventory
  FOR SELECT USING (TRUE);

-- Solo warehouse/admin modifican stock
CREATE POLICY "inventory_write_warehouse" ON inventory
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin', 'warehouse'))
  );

-- ============================================================
-- INVENTORY MOVEMENTS
-- ============================================================
ALTER TABLE inventory_movements ENABLE ROW LEVEL SECURITY;

CREATE POLICY "inv_movements_select_warehouse" ON inventory_movements
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin', 'warehouse'))
  );

CREATE POLICY "inv_movements_insert_warehouse" ON inventory_movements
  FOR INSERT WITH CHECK (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin', 'warehouse'))
  );

-- ============================================================
-- PRODUCT PRICES (públicos para lectura)
-- ============================================================
ALTER TABLE product_prices ENABLE ROW LEVEL SECURITY;

CREATE POLICY "product_prices_select_all" ON product_prices
  FOR SELECT USING (is_active = TRUE);

CREATE POLICY "product_prices_write_admin" ON product_prices
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- OFFERS (públicas para lectura)
-- ============================================================
ALTER TABLE offers ENABLE ROW LEVEL SECURITY;

CREATE POLICY "offers_select_all" ON offers
  FOR SELECT USING (is_active = TRUE AND (ends_at IS NULL OR ends_at > NOW()));

CREATE POLICY "offers_select_admin" ON offers
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

CREATE POLICY "offers_write_admin" ON offers
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- ORDERS
-- ============================================================
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;

-- Usuarios ven sus propios pedidos
CREATE POLICY "orders_select_own" ON orders
  FOR SELECT USING (auth.uid() = customer_id);

-- Admins y ventas ven todos los pedidos
CREATE POLICY "orders_select_admin" ON orders
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin', 'sales'))
  );

-- Cualquier usuario autenticado puede crear pedidos (se valida customer_id)
CREATE POLICY "orders_insert_auth" ON orders
  FOR INSERT WITH CHECK (auth.uid() = customer_id OR customer_id IS NULL);

-- Usuarios modifican solo sus pedidos en estado draft
CREATE POLICY "orders_update_own_draft" ON orders
  FOR UPDATE USING (auth.uid() = customer_id AND status = 'draft');

-- Admins y ventas modifican cualquier pedido
CREATE POLICY "orders_update_admin" ON orders
  FOR UPDATE USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin', 'sales'))
  );

-- ============================================================
-- ORDER ITEMS
-- ============================================================
ALTER TABLE order_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY "order_items_select_own" ON order_items
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM orders WHERE id = order_id AND customer_id = auth.uid())
  );

CREATE POLICY "order_items_select_admin" ON order_items
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin', 'sales'))
  );

CREATE POLICY "order_items_insert_own" ON order_items
  FOR INSERT WITH CHECK (
    EXISTS (SELECT 1 FROM orders WHERE id = order_id AND (customer_id = auth.uid() OR customer_id IS NULL))
  );

-- ============================================================
-- FAVORITES
-- ============================================================
ALTER TABLE favorites ENABLE ROW LEVEL SECURITY;

CREATE POLICY "favorites_select_own" ON favorites
  FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "favorites_insert_own" ON favorites
  FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "favorites_delete_own" ON favorites
  FOR DELETE USING (auth.uid() = user_id);

-- ============================================================
-- LISTS
-- ============================================================
ALTER TABLE lists ENABLE ROW LEVEL SECURITY;

CREATE POLICY "lists_select_own" ON lists
  FOR SELECT USING (auth.uid() = user_id OR is_public = TRUE);

CREATE POLICY "lists_write_own" ON lists
  FOR ALL USING (auth.uid() = user_id);

-- ============================================================
-- LIST ITEMS
-- ============================================================
ALTER TABLE list_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY "list_items_select_own" ON list_items
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM lists WHERE id = list_id AND (user_id = auth.uid() OR is_public = TRUE))
  );

CREATE POLICY "list_items_write_own" ON list_items
  FOR ALL USING (
    EXISTS (SELECT 1 FROM lists WHERE id = list_id AND user_id = auth.uid())
  );

-- ============================================================
-- STOCK ALERTS
-- ============================================================
ALTER TABLE stock_alerts ENABLE ROW LEVEL SECURITY;

CREATE POLICY "stock_alerts_own" ON stock_alerts
  FOR ALL USING (auth.uid() = user_id);

CREATE POLICY "stock_alerts_admin" ON stock_alerts
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- SEARCH LOGS (solo admins leen, sistema escribe)
-- ============================================================
ALTER TABLE search_logs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "search_logs_insert_all" ON search_logs
  FOR INSERT WITH CHECK (TRUE);

CREATE POLICY "search_logs_select_admin" ON search_logs
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- SEARCH NO RESULTS
-- ============================================================
ALTER TABLE search_no_results ENABLE ROW LEVEL SECURITY;

CREATE POLICY "search_no_results_select_admin" ON search_no_results
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- PRODUCT VIEWS
-- ============================================================
ALTER TABLE product_views ENABLE ROW LEVEL SECURITY;

CREATE POLICY "product_views_insert_all" ON product_views
  FOR INSERT WITH CHECK (TRUE);

CREATE POLICY "product_views_select_admin" ON product_views
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

-- ============================================================
-- NOTIFICATIONS
-- ============================================================
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

CREATE POLICY "notifications_own" ON notifications
  FOR ALL USING (auth.uid() = user_id);

-- ============================================================
-- AUDIT LOGS (solo admins)
-- ============================================================
ALTER TABLE audit_logs ENABLE ROW LEVEL SECURITY;

CREATE POLICY "audit_logs_select_admin" ON audit_logs
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );

CREATE POLICY "audit_logs_insert_system" ON audit_logs
  FOR INSERT WITH CHECK (TRUE);

-- ============================================================
-- SETTINGS (lectura pública, escritura solo super_admin)
-- ============================================================
ALTER TABLE settings ENABLE ROW LEVEL SECURITY;

CREATE POLICY "settings_select_all" ON settings
  FOR SELECT USING (TRUE);

CREATE POLICY "settings_write_super_admin" ON settings
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role = 'super_admin')
  );

-- ============================================================
-- PRICE LISTS (lectura pública)
-- ============================================================
ALTER TABLE price_lists ENABLE ROW LEVEL SECURITY;

CREATE POLICY "price_lists_select_all" ON price_lists
  FOR SELECT USING (is_active = TRUE);

CREATE POLICY "price_lists_write_admin" ON price_lists
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles WHERE user_id = auth.uid() AND role IN ('super_admin', 'admin'))
  );
