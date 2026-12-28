# Step-by-step guide (BigQuery + Power BI)

**The question you are answering:** Where is this warehouse losing labor hours, and what would fixing it save?

**The path:** CSV files → BigQuery (clean with SQL) → Power BI (model, DAX, report) → memo → GitHub → resume

All data is simulated. Say so everywhere you show this project.

| Step | You do | You finish with |
|---|---|---|
| 1 | Create a BigQuery dataset | `warehouse` dataset |
| 2 | Upload 7 CSV files | 7 `stg_` tables |
| 3 | Run the dimension script | 5 `dim_` tables |
| 4 | Look for data problems | A list of 5 problems |
| 5 | Fill in 13 blanks of SQL | 3 `fact_` tables |
| 6 | Run the checks | 8 PASS results |
| 7 | Connect Power BI, build the model | Star schema with 9 relationships |
| 8 | Add DAX measures | About 20 measures |
| 9 | Build 3 report pages | Finished dashboard |
| 10 | Run one statistical test | One proven finding |
| 11 | Write the memo | 1 page |
| 12 | Publish and add to resume | GitHub link |

---

## Step 1. Create the dataset in BigQuery

1. Open https://console.cloud.google.com/bigquery and sign in.
2. Pick your project at the top, or create one. The free **sandbox** is enough and needs no credit card.
3. In the **Explorer** pane, click the three dots beside your project name, then **Create dataset**.
4. Dataset ID: `warehouse` (exactly this, because the SQL uses it). Location: **US**. Click **Create dataset**.

**Sandbox limits to know**
- Tables are deleted after 60 days. Save your SQL files, so you can rebuild.
- `INSERT` is blocked. That is why every script uses `CREATE OR REPLACE TABLE ... AS SELECT`.

## Step 2. Upload the 7 CSV files

These become **staging tables**: raw copies that you never edit. Repeat for each file in `data_raw/`:

1. Click the `warehouse` dataset, then **Create table**.
2. **Create table from:** Upload. **Select file:** Browse to the CSV. **File format:** CSV.
3. **Table:** use the name from this list.

| File | Table name | Rows you should get |
|---|---|---|
| `wms_picks.csv` | `stg_wms_picks` | 95,863 |
| `timekeeping_punches.csv` | `stg_timekeeping_punches` | 6,281 |
| `orders.csv` | `stg_orders` | 39,681 |
| `employees.csv` | `stg_employees` | 48 |
| `products.csv` | `stg_products` | 200 |
| `shifts.csv` | `stg_shifts` | 2 |
| `zones.csv` | `stg_zones` | 5 |

4. **Schema:** leave **Auto-detect** off. Click **Edit as text** and paste that table's schema from `bigquery/00_upload_schemas.md`.
5. Open **Advanced options** and set **Header rows to skip** to `1`.
6. Click **Create table**. Open the table's **Details** tab and compare the row count.

**If a count is one too high,** the header was loaded as data. Delete the table and repeat with step 5.

## Step 3. Create the dimension tables

Dimensions are the lists you filter by: date, shift, zone, product and employee.

1. Open a new query tab.
2. Paste all of `bigquery/01_dimensions.sql` and click **Run**.
3. Refresh the dataset. You should see `dim_date` (182 rows), `dim_employee` (49), `dim_product` (200), `dim_shift` (2) and `dim_zone` (5).

`dim_employee` has 49 rows, not 48, because of the extra `UNKNOWN` row. Some picks used a shared login, so we can't tell who did them. Keeping them as UNKNOWN keeps the unit totals right.

## Step 4. Find the data problems

Paste `bigquery/02_profile.sql`. Highlight **one query at a time** and click **Run**. Write down what you find; it becomes the "data cleaning" part of your README.

| Query | You should find | What to do about it |
|---|---|---|
| Q1 | 949 extra rows | Keep one row per task |
| Q2 | 15 spellings for 5 zones (`C`, `Zone C`, `c `) | Convert to one letter |
| Q3 | 5 ID formats, including `TEMP-99` | Standardize; mark shared logins UNKNOWN |
| Q4 | 94 missing clock-outs | Estimate them and flag the rows |
| Q5 | 611 evening tasks after midnight | Assign them to the previous day |

## Step 5. Clean the data

Open `bigquery/03_cleaning.sql`. Replace each `____` with your SQL. Work in order, because `fact_labor` uses `fact_picks`. Highlight one full `CREATE ... ;` statement and click **Run**.

### Part A: `fact_picks` (blanks 1-7)

| Blank | Goal | How |
|---|---|---|
| 1 | Number the copies of each task | `PARTITION BY` the column that should be unique. Copies of the same task then get 1, 2, ... |
| 2 | Turn every ID format into `EMP-1007` | All formats end in the same 4 digits. `TRIM(x)` removes spaces, `RIGHT(x, 4)` takes the last 4 characters, `CONCAT('EMP-', x)` adds the prefix |
| 3 | Turn every zone label into one letter | `TRIM`, then `UPPER`, then `RIGHT(x, 1)` |
| 4 | Keep only the first copy | Filter on the row number from blank 1 |
| 5 | Find the day the shift started | Subtract 5 hours, then take the date. 00:40 on Tuesday becomes 19:40 on Monday: `DATE(DATETIME_SUB(x, INTERVAL n HOUR))`. The earliest shift starts about 6:00, so it stays on its own day |
| 6 | Use `UNKNOWN` when no employee matches | A `LEFT JOIN` gives NULL when there is no match. `COALESCE(x, 'fallback')` replaces NULL |
| 7 | Hours spent on the task | `DATETIME_DIFF(end, start, SECOND)` divided by 3600. Don't use `HOUR`: it returns whole numbers only |

### Part B: `fact_labor` (blanks 8-12)

| Blank | Goal | How |
|---|---|---|
| 8 | Flag estimated clock-outs | `IF(condition, 1, 0)` with `IS NULL` |
| 9 | Remove the unpaid break | It is 30 minutes. Write it in hours |
| 10 | Restart the running total for each employee, each week | Two items: the employee, and the week. `DATE_TRUNC(work_date, WEEK(MONDAY))` gives each week's Monday |
| 11 | Overtime = hours above 40 in the week | See the example below |
| 12 | Cost with overtime at 1.5x | All paid hours at the normal rate, plus an extra half rate for overtime hours |

**Blank 11 example.** Someone works 8 hours a day:

| Day | Running total | Total - 40 | Overtime that day |
|---|---|---|---|
| Thu | 32 | -8 | 0 |
| Fri | 40 | 0 | 0 |
| Sat | 48 | 8 | 8 |

You need the running total minus 40, but never below 0 and never more than that day's hours. `GREATEST(0, x)` sets the floor and `LEAST(a, b)` sets the ceiling.

**Already written for you:** a missing clock-out is replaced by the scheduled shift end or the employee's last task, whichever is later. Read it until you can explain it.

### Part C: `fact_orders` (blank 13)
Compare the shipped time with the promised time using `IF(condition, 1, 0)`. The rest of the statement shows how to `CAST` text to `DATETIME`.

**Stuck?** Try for a while, then compare just that blank with `solution/bigquery_solution.sql`.

## Step 6. Check your work

Run both queries in `bigquery/04_checks.sql`, one at a time. Q1 should show **PASS** on all 8 rows. Q2 should match:

| Units | Direct hours | Paid hours | Overtime hours | Labor cost | On-time % |
|---|---|---|---|---|---|
| 3,339,425 | about 43,027 | 51,640.8 | 3,338.5 | 1,200,574 | 93.59 |

| If this is wrong | Look at |
|---|---|
| Units too high | Blanks 1 and 4 |
| Too many UNKNOWN employees | Blank 2 |
| Sunday tasks | Blank 5 |
| Paid hours | Blank 9 |
| Overtime | Blanks 10 and 11 |
| Labor cost only | Blank 12 |

Save your finished SQL into `bigquery/03_cleaning.sql`. You will publish it.

## Step 7. Connect Power BI and build the model

**Connect**
1. In Power BI Desktop: **Get data**, search for **Google BigQuery**, then **Connect**.
2. Click **OK**, sign in with the same Google account, then **Connect**.
3. In the Navigator, open your project, then `warehouse`. Tick the 5 `dim_` and 3 `fact_` tables only, not `stg_`.
4. Click **Load**. If asked, choose **Import**.

**If you get an error**
- *Access Denied ... bigquery.jobs.create*: reconnect, open **Advanced options**, and enter your project ID as the **Billing Project ID**.
- *Storage API error*: in the same place, set **Use Storage API** to false.

**Create relationships.** In **Model view**, open **Manage relationships** and delete any that Power BI guessed. Then drag from each dimension to the fact:

| From (one) | To (many) |
|---|---|
| `dim_date[date]` | `fact_picks[work_date]` |
| `dim_date[date]` | `fact_labor[work_date]` |
| `dim_date[date]` | `fact_orders[ship_date]` |
| `dim_shift[shift_id]` | `fact_picks[shift_id]` |
| `dim_shift[shift_id]` | `fact_labor[shift_id]` |
| `dim_employee[employee_id]` | `fact_picks[employee_id]` |
| `dim_employee[employee_id]` | `fact_labor[employee_id]` |
| `dim_zone[zone_id]` | `fact_picks[zone_id]` |
| `dim_product[sku]` | `fact_picks[sku]` |

Each one should be **One to many (1:\*)** with cross-filter direction **Single**. Never connect two fact tables.

**Finish the model**
1. Select `dim_date`, choose **Mark as date table**, and pick `date`.
2. Select `month_name`, then **Sort by column** > `month_start`. Sort `day_name` by `day_of_week`.
3. Take a screenshot of Model view. The posting asks for back-end data modeling, and this is your proof.

## Step 8. Add the DAX measures

1. Choose **Home > Enter data**, name the table `_Measures`, and load it. This keeps your measures together.
2. Select `_Measures`, choose **New measure**, and add the measures from `dax/measures.md` in order. Later ones use earlier ones.
3. Before the savings measures, create the slider: **Modeling > New parameter > Numeric range**. Name `Gap Closed`, decimal number, minimum 0, maximum 1, increment 0.05, default 0.5.
4. Format percentages as %, and costs as currency.

**Test before designing.** Put these in cards with no filters:

| Measure | Expected |
|---|---|
| UPH Paid | 64.7 |
| UPH Direct | 77.6 |
| Cost per Unit | $0.36 |
| Pick Accuracy | 99.68% |
| On-Time % | 93.59% |
| Overtime % | 6.5% |

**The key idea:** *paid hours* come from the time clock. *Direct hours* are time spent on pick tasks. The time clock doesn't record zones, so only direct hours can be split by zone.

## Step 9. Build the 3 pages

**Page 1: Site overview** (for the site leader)
- 4 cards: UPH Paid, Cost per Unit, On-Time %, Pick Accuracy
- Line chart: `week_start` on the X-axis, UPH Direct 4W as the value. The first 3 weeks have less than 4 weeks of history.
- Slicer: `month_name`

**Page 2: Labor deep dive** (for the shift supervisor)

| Visual | Fields | You should see |
|---|---|---|
| Clustered bar | `zone_name`; UPH Direct and `target_uph` (set to Maximum) | Mezzanine: 62 vs. a target of 78 |
| Bar | `shift_name`; Unrecorded % | Evening 19.5%, Day 13.9% |
| Column | `month_name`; Overtime % | November 13.5%, other months 4-6% |

**Page 3: Savings simulator** (for finance)
- The Gap Closed slider
- Slicer: `zone_name`
- Cards: Hours Above Target, Modeled Savings
- Text box: "Simulated data. Savings are modeled for 26 weeks and assume freed hours reduce overtime or hiring."
- **Check:** Mezzanine with the slider at 1.00 gives about $43,200. At 0.50 it gives about $21,600.

**Design tips:** write the finding as the chart title ("Mezzanine picks 20% below target", not "UPH by zone"). Use one color plus one highlight color. Turn off extra gridlines.

## Step 10. Run the statistical test

**Question:** are picking errors more likely late in a long shift?

Run `bigquery/05_error_test.sql`. You should get about **0.94%** errors after 8.5 hours, **0.30%** before, and a z-score of about **29.5**. A z-score above 1.96 means the difference is unlikely to be chance.

**Be careful how you say it:** "Errors were about 3 times as likely in extended hours." Don't say long shifts *cause* errors; this test alone can't show that. The z-score also treats every unit as independent, which is a simplification.

## Step 11. Write the one-page memo

Address it to a site leader who has 2 minutes.

1. **Bottom line** (1-2 sentences): the biggest problem and its modeled value.
2. **Three findings,** each with one number.
3. **Three actions,** each with an owner. For example: study the Mezzanine pick path (operations manager), review the evening start-up routine (shift supervisor), plan November staffing earlier (HR).
4. **Limits:** simulated data, 94 estimated clock-outs, about 1% of tasks with an unknown employee, simplified overtime rule.

Write it in your own words, so you can defend it in an interview.

## Step 12. Publish it and update your resume

1. Create a public GitHub repository named `warehouse-labor-dashboard`.
2. Upload `data_raw/`, `bigquery/`, `dax/`, `generate_data.py`, `README.md`, your `.pbix`, your memo, and screenshots of the 3 pages and the model. Leave out `solution/`, `GUIDE.md` and `old_sqlite_version/`.
3. Put the screenshots and your three findings at the top of `README.md`. Keep the simulated data note.
4. Record a 2-minute video: the question, the model, the biggest finding, the savings slider.
5. Add this to your resume **only after it is finished**:

> **Warehouse Labor Productivity Dashboard (BigQuery, SQL, Power BI, DAX)**
> - Cleaned about 96,000 rows of simulated WMS data in BigQuery and joined it with timekeeping records in a star schema to track units per hour, cost per unit and overtime.
> - Built a 3-page Power BI report with a what-if savings model, and summarized findings in a one-page memo for site leadership.

**Practice these interview questions**
- Why did you use a star schema?
- How did you handle missing clock-outs, and what is the risk?
- Why can't you show paid hours by zone?
- Why compare a zone with its own target instead of the site average?
- What would you do differently with real data?
