-- E-commerce Order and Inventory Database (PostgreSQL 14+)
-- Run one section at a time, on an empty database.

-- ========== 1. TABLES ==========


CREATE TABLE categories (
    category_id SERIAL PRIMARY KEY,
    name        TEXT NOT NULL UNIQUE
);

CREATE TABLE products (
    product_id  IDENTITY(1,1) PRIMARY KEY,
    category_id INT NOT NULL REFERENCES categories,
    name        TEXT NOT NULL,
    price       NUMERIC(10,2) NOT NULL CHECK (price > 0)
);

CREATE TABLE products (
    product_id  INT IDENTITY(1,1) PRIMARY KEY,
    category_id INT NOT NULL REFERENCES categories(category_id),
    name        NVARCHAR(200) NOT NULL,
    price       DECIMAL(10,2) NOT NULL CHECK (price > 0)
);

CREATE TABLE inventory (
    product_id INT PRIMARY KEY REFERENCES products(product_id),
    quantity   INT NOT NULL CHECK (quantity >= 0)
);

CREATE TABLE customers (
    customer_id INT IDENTITY(1,1) PRIMARY KEY,
    name        NVARCHAR(100) NOT NULL,
    email       NVARCHAR(255) NOT NULL UNIQUE,
    city        NVARCHAR(100),
    created_at  DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

CREATE TABLE orders (
    order_id    INT IDENTITY(1,1) PRIMARY KEY,
    customer_id INT NOT NULL REFERENCES customers(customer_id),
    order_date  DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    status      NVARCHAR(20) NOT NULL DEFAULT 'placed'
                CHECK (status IN ('placed','shipped','delivered','cancelled'))
);

CREATE TABLE order_items (
    order_id   INT NOT NULL REFERENCES orders(order_id),
    product_id INT NOT NULL REFERENCES products(product_id),
    quantity   INT NOT NULL CHECK (quantity > 0),
    unit_price DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (order_id, product_id)
);

CREATE TABLE payments (
    payment_id INT IDENTITY(1,1) PRIMARY KEY,
    order_id   INT NOT NULL REFERENCES orders(order_id),
    amount     DECIMAL(12,2) NOT NULL CHECK (amount > 0),
    method     NVARCHAR(10) NOT NULL CHECK (method IN ('card','upi','cod')),
    paid_at    DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);

CREATE TABLE returns (
    return_id   INT IDENTITY(1,1) PRIMARY KEY,
    order_id    INT NOT NULL,
    product_id  INT NOT NULL,
    quantity    INT NOT NULL CHECK (quantity > 0),
    returned_at DATETIME2 NOT NULL DEFAULT SYSDATETIME(),
    FOREIGN KEY (order_id, product_id) REFERENCES order_items(order_id, product_id)
);

-- ========== 2. SAMPLE DATA ==========

-- 1. Add the 5 categories (run once)
INSERT INTO categories (name)
VALUES ('Electronics'), ('Books'), ('Clothing'), ('Home'), ('Sports');

-- 2. Add 500 sample products
WITH numbers AS (
    SELECT TOP (500) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS g
    FROM sys.all_objects a
    CROSS JOIN sys.all_objects b
)
INSERT INTO products (category_id, name, price)
SELECT 1 + g % 5,
       'Product ' + CAST(g AS NVARCHAR(10)),
       ROUND(100 + (ABS(CHECKSUM(NEWID())) % 490000) / 100.0, 2)
FROM numbers;


--SELECT  * FROM products;

-- 1. Stock for every product (random 0 to 199)
INSERT INTO inventory (product_id, quantity)
SELECT product_id, ABS(CHECKSUM(NEWID())) % 200
FROM products;

-- 2. 20,000 customers
WITH numbers AS (
    SELECT TOP (20000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS g
    FROM sys.all_objects a
    CROSS JOIN sys.all_objects b
)
INSERT INTO customers (name, email, city)
SELECT 'Customer ' + CAST(g AS NVARCHAR(10)),
       'user' + CAST(g AS NVARCHAR(10)) + '@example.com',
       CHOOSE(CAST(1 + g % 5 AS INT), 'Kolkata', 'Delhi', 'Mumbai', 'Bengaluru', 'Chennai')
FROM numbers;

-- 3. 400,000 orders (may take a minute)
WITH numbers AS (
    SELECT TOP (400000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS g
    FROM sys.all_objects a
    CROSS JOIN sys.all_objects b
)
INSERT INTO orders (customer_id, order_date, status)
SELECT 1 + x.r1 % 20000,
       DATEADD(MINUTE, -(x.r2 % 1051200), SYSDATETIME()),
       CHOOSE(1 + x.r3 % 4, 'placed', 'shipped', 'delivered', 'cancelled')
FROM numbers
CROSS APPLY (
    SELECT ABS(CHECKSUM(NEWID())) AS r1,
           ABS(CHECKSUM(NEWID())) AS r2,
           ABS(CHECKSUM(NEWID())) AS r3
) x;

-- 4. Check the counts
--SELECT (SELECT COUNT(*) FROM inventory) AS inventory_rows,
--       (SELECT COUNT(*) FROM customers) AS customer_rows,
--       (SELECT COUNT(*) FROM orders)    AS order_rows;

-- 1. Order items: 3 different products per order (about 1.2 million rows)
INSERT INTO order_items (order_id, product_id, quantity, unit_price)
SELECT o.order_id,
       p.product_id,
       1 + ABS(CHECKSUM(NEWID())) % 3,
       p.price
FROM orders o
CROSS JOIN (VALUES (0), (1), (2)) AS v(n)
JOIN products p
  ON p.product_id = 1 + (o.order_id * 7 + v.n * 101) % 500;

-- 2. Payments: one per order, skipping cancelled orders
INSERT INTO payments (order_id, amount, method, paid_at)
SELECT o.order_id,
       SUM(i.quantity * i.unit_price),
       CHOOSE(1 + o.order_id % 3, 'card', 'upi', 'cod'),
       o.order_date
FROM orders o
JOIN order_items i ON i.order_id = o.order_id
WHERE o.status <> 'cancelled'
GROUP BY o.order_id, o.order_date;

-- 3. Returns: about 3% of items from old delivered orders
INSERT INTO returns (order_id, product_id, quantity, returned_at)
SELECT i.order_id,
       i.product_id,
       1,
       DATEADD(DAY, 10, o.order_date)
FROM order_items i
JOIN orders o ON o.order_id = i.order_id
WHERE o.status = 'delivered'
  AND o.order_date < DATEADD(DAY, -10, SYSDATETIME())
  AND ABS(CHECKSUM(i.order_id, i.product_id)) % 100 < 3;

SELECT COUNT(*) AS return_rows FROM returns;

-- 4. Check the counts
--SELECT (SELECT COUNT(*) FROM order_items) AS item_rows,
--       (SELECT COUNT(*) FROM payments)    AS payment_rows,
--       (SELECT COUNT(*) FROM returns)     AS return_rows;

--       SELECT COUNT(*) FROM returns;

-- 1. Monthly revenue and growth %
WITH monthly AS (
    SELECT DATEFROMPARTS(YEAR(o.order_date), MONTH(o.order_date), 1) AS month,
           SUM(i.quantity * i.unit_price) AS revenue
    FROM orders o
    JOIN order_items i ON i.order_id = o.order_id
    WHERE o.status <> 'cancelled'
    GROUP BY DATEFROMPARTS(YEAR(o.order_date), MONTH(o.order_date), 1)
)
SELECT month,
       revenue,
       ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY month))
             / LAG(revenue) OVER (ORDER BY month), 2) AS growth_pct
FROM monthly
ORDER BY month;

-- 2. Top 3 products in each category by revenue
SELECT category, product, revenue, rnk
FROM (
    SELECT c.name AS category,
           p.name AS product,
           SUM(i.quantity * i.unit_price) AS revenue,
           RANK() OVER (PARTITION BY c.category_id
                        ORDER BY SUM(i.quantity * i.unit_price) DESC) AS rnk
    FROM order_items i
    JOIN orders o     ON o.order_id = i.order_id
    JOIN products p   ON p.product_id = i.product_id
    JOIN categories c ON c.category_id = p.category_id
    WHERE o.status <> 'cancelled'
    GROUP BY c.category_id, c.name, p.product_id, p.name
) t
WHERE rnk <= 3
ORDER BY category, rnk;

-- 3. Customers who ordered more than once (top 20)
SELECT TOP (20) customer_id, COUNT(*) AS order_count
FROM orders
WHERE status <> 'cancelled'
GROUP BY customer_id
HAVING COUNT(*) > 1
ORDER BY order_count DESC;

-- 4. Products with low stock
SELECT p.name, v.quantity
FROM inventory v
JOIN products p ON p.product_id = v.product_id
WHERE v.quantity < 20
ORDER BY v.quantity;

-- 1. Log table
CREATE TABLE inventory_log (
    log_id     INT IDENTITY(1,1) PRIMARY KEY,
    product_id INT NOT NULL,
    old_qty    INT NOT NULL,
    new_qty    INT NOT NULL,
    changed_at DATETIME2 NOT NULL DEFAULT SYSDATETIME()
);
GO

-- 2. Trigger: runs automatically whenever inventory quantity is updated
CREATE TRIGGER trg_inventory_log
ON inventory
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO inventory_log (product_id, old_qty, new_qty)
    SELECT d.product_id, d.quantity, i.quantity
    FROM deleted d
    JOIN inserted i ON i.product_id = d.product_id
    WHERE d.quantity <> i.quantity;
END;
GO

-- 3. Test it
--UPDATE inventory SET quantity = quantity - 1 WHERE product_id = 1;
--SELECT * FROM inventory_log;

CREATE PROCEDURE place_order
    @customer INT,
    @product  INT,
    @qty      INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @order_id INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Reduce stock only if enough is available.
        -- The row lock from this UPDATE stops two buyers taking the same stock.
        UPDATE inventory
        SET quantity = quantity - @qty
        WHERE product_id = @product
          AND quantity >= @qty
          AND @qty > 0;

        IF @@ROWCOUNT = 0
            THROW 50001, 'Not enough stock or invalid quantity', 1;

        -- Create the order
        INSERT INTO orders (customer_id) VALUES (@customer);
        SET @order_id = SCOPE_IDENTITY();

        -- Add the product to the order
        INSERT INTO order_items (order_id, product_id, quantity, unit_price)
        SELECT @order_id, product_id, @qty, price
        FROM products
        WHERE product_id = @product;

        COMMIT TRANSACTION;

        SELECT @order_id AS new_order_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO

-- Test 1: a valid order
--DECLARE @p INT = (SELECT TOP (1) product_id FROM inventory WHERE quantity > 5);
--EXEC place_order @customer = 1, @product = @p, @qty = 1;

--SELECT * FROM inventory_log;   -- the trigger should have logged the change

-- Test 2: too much quantity, should fail with an error
--EXEC place_order @customer = 1, @product = 1, @qty = 99999;

-- Turn on timing and read counts
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
UPDATE STATISTICS orders;

-- BEFORE: run this and note the numbers in the Messages tab
SELECT * FROM orders WHERE customer_id = 123 ORDER BY order_date DESC;

-- Create the index
CREATE INDEX idx_orders_customer_date ON orders (customer_id, order_date DESC);

-- AFTER: run the same query again and compare
--SELECT * FROM orders WHERE customer_id = 123 ORDER BY order_date DESC;


--SELECT name FROM sys.indexes
--WHERE object_id = OBJECT_ID('orders') AND name = 'idx_orders_customer_date';

