[README.md](https://github.com/user-attachments/files/36904229/README.md)
# Warehouse Labor Productivity & Cost Dashboard

**Question:** Where is this warehouse losing labor hours, and what would fixing it save?

> **All data is simulated** by `generate_data.py`. It does not come from any real company, and all savings are modeled.

**Tools:** BigQuery (SQL), Power BI, DAX

## Data
26 weeks (Jun 1 - Nov 29, 2026), 48 employees, 2 shifts, 5 zones.

| File in `data_raw/` | Stands in for | One row is |
|---|---|---|
| `wms_picks.csv` | Warehouse Management System | a pick task |
| `timekeeping_punches.csv` | Timekeeping system | an employee's workday |
| `orders.csv` | Order system | an order |
| `employees`, `products`, `zones`, `shifts` | Reference lists | one item |

Each shift includes a 30-minute unpaid break. Overtime is simplified to hours over 40 per week.

## Star schema
```mermaid
erDiagram
    dim_date ||--o{ fact_picks : work_date
    dim_shift ||--o{ fact_picks : shift_id
    dim_employee ||--o{ fact_picks : employee_id
    dim_zone ||--o{ fact_picks : zone_id
    dim_product ||--o{ fact_picks : sku
    dim_date ||--o{ fact_labor : work_date
    dim_shift ||--o{ fact_labor : shift_id
    dim_employee ||--o{ fact_labor : employee_id
    dim_date ||--o{ fact_orders : ship_date
```

## How to run
1. Load `data_raw/` into a BigQuery dataset named `warehouse`, using `bigquery/00_upload_schemas.md`.
2. Run the scripts in `bigquery/` in number order.
3. Import the `dim_` and `fact_` tables into Power BI and add the measures in `dax/measures.md`.
