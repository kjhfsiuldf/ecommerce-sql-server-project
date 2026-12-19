# ecommerce-sql-server-project
E-commerce order and inventory database in SQL Server: schema design, triggers, transactional stored procedures, analytical queries and index tuning.
## Overview
A database for an online shop, built in SQL Server. It stores customers, products, stock, orders, payments and returns, and answers business questions such as monthly revenue and best-selling products.

**Tools:** SQL Server, SSMS, T-SQL

## Database Design
| Table | Purpose |
| --- | --- |
| categories | Product groups |
| products | Items for sale and their prices |
| inventory | Stock left for each product |
| customers | Customer details |
| orders | One row per purchase |
| order_items | Products inside each order |
| payments | Payment amount and method |
| returns | Items sent back |
| inventory_log | History of every stock change |

Tables are linked with primary keys and foreign keys, and `CHECK` constraints keep the data valid (for example, stock cannot go below zero).

![ER Diagram](er_diagram.png)

## Test Data
| Table | Rows |
| --- | --- |
| customers | 20,000 |
| products | 500 |
| orders | 400,000 |
| order_items | 1,200,000 |
| payments | about 300,000 |
| returns | about 9,000 |

The data is synthetic and was generated with T-SQL scripts.

## Key Features
- **Stored procedure `place_order`:** reduces stock, creates the order and adds the items in one transaction. If anything fails, everything is rolled back, so stock cannot be oversold.
- **Trigger `trg_inventory_log`:** automatically records the old and new quantity whenever stock changes.
- **Analytical queries:** CTEs, joins and window functions (`LAG`, `RANK`) for monthly revenue growth, top 3 products per category, repeat customers and low stock.
- **Indexing:** an index on `orders (customer_id, order_date DESC)` to speed up customer order lookups.

## Performance Results
| Query | Before index | After index |
| --- | --- | --- |
| Orders by customer | [X] logical reads, [X] ms | [Y] logical reads, [Y] ms |
| [Second query] | [X] | [Y] |
| [Third query] | [X] | [Y] |

The execution plan changed from a table scan to an index seek.

## How to Run
1. Create a database named `ecommerce` in SQL Server.
2. Open `ecommerce_sqlserver.sql` in SSMS.
3. Run the sections in order: tables, sample data, queries, trigger, stored procedure, performance tests.

## What I Learned
- Designing a normalized database with primary keys, foreign keys and constraints
- Using transactions and rollback so an order can never be half-saved
- Writing triggers that log changes automatically
- Using CTEs and window functions for business reports
- Reading execution plans and using indexes to make queries faster
