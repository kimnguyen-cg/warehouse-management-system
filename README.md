# warehouse-management-system[README.md](https://github.com/user-attachments/files/36903311/README.md)
# Warehouse Labor Productivity & Cost Dashboard

**Question:** Where is this warehouse losing labor hours, and what would fixing it save?

> **All data is simulated** by `generate_data.py`. It does not come from any real company, and all savings are modeled.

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

## Steps
1. **Clean:** complete the three TODOs in `sql/02_cleaning.sql`, then run `py build_database.py` until every check says PASS. `warehouse.db` opens in any SQLite tool, such as DB Browser for SQLite.
2. **Load:** in Power BI, import the eight CSVs from `data_clean/`. Set date columns to Date and `_ts` columns to Date/Time.
3. **Model:** create exactly the nine relationships above, one-to-many and single direction. Delete any others Power BI adds, especially between fact tables. Mark `dim_date` as the date table, and sort `month_name` by `month_start` and `day_name` by `day_of_week` (sorting months needs one `month_start` per name, which this data has).
4. **Measure:** add the DAX in `dax/measures.md`.
5. **Build three pages:**
   - **Site overview:** cards for UPH Paid, Cost per Unit, On-Time % and Pick Accuracy; 4-week UPH trend
   - **Labor deep dive:** UPH Direct vs. target by zone; Unrecorded % by shift; Overtime % by month
   - **Savings simulator:** Gap Closed slider, zone slicer, Modeled Savings card
6. **Test:** are picking errors more likely late in a long shift?
7. **Memo:** one page with three findings, three actions and the modeled savings.

Shift and zone slicers don't affect On-Time %, because orders aren't linked to them.

Check your totals against `solution/ANSWERS.md`. Try each step before opening `solution/`.
