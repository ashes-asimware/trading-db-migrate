# PostgreSQL in Docker: setup and decisions

This creates two separate PostgreSQL 18 servers in Docker Desktop on Windows:

| | Pre-prod | Prod |
| --- | --- | --- |
| Use | All write tests | The final live database |
| Address | `localhost:5432` (5433 if 5432 is taken) | `localhost:5434` (5435 or 5436 if taken) |
| Starts | On the first setup run | Only when you ask for it |
| Database | `trading` | `trading` |

Each has its own storage and passwords. Both contain users and permissions but no tables yet; those come from the source schema.

## Set up on Windows

You need Docker Desktop and Git.

1. Start Docker Desktop and wait until it says "Engine running".
2. Open PowerShell and download the repo. Use a folder outside OneDrive, so the passwords file is not copied to the cloud.

   ```powershell
   git clone https://github.com/ashes-asimware/trading-db-migrate.git C:\dev\trading-db-migrate
   cd C:\dev\trading-db-migrate
   ```

3. Create, start and check pre-prod.

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\setup.ps1
   ```

It ends with "The preprod database is ready" and shows the port. The first run downloads PostgreSQL.

The script writes random passwords and the chosen ports to `.env`. Git ignores that file. Keep it: the databases do not accept new passwords just because the file changes.

Create prod when it is time for the cutover:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\setup.ps1 -Environment prod
```

Running either command again is safe. It keeps the data and passwords, and repeats the checks.

## Users

| User | Can do | Use for |
| --- | --- | --- |
| `trading_owner` | Create and change tables and procedures | Schema changes and data migration |
| `trading_app` | Read and write data, run procedures | Python apps |
| `trading_readonly` | Read data | Reports, comparisons |
| `postgres` | Everything | Administration only |

Create every table and procedure as `trading_owner`. The other users then get the right permissions automatically, in any schema.

An app connects with `postgresql://trading_app:<password>@localhost:<port>/trading`. Keep that address in an environment variable, so moving to another host needs no code change.

## Everyday commands

Run these in the repo folder. Replace `preprod` with `prod` where needed.

| Task | Command |
| --- | --- |
| Open a SQL prompt | `docker compose exec preprod psql -U postgres -d trading` |
| Stop | `docker compose stop preprod` |
| Start | `docker compose up -d preprod` |
| See the log | `docker compose logs preprod` |
| Back up | `docker compose exec preprod pg_dump -U postgres -d trading -Fc -f /backups/preprod.dump` |

Backups land in the `backups` folder. They contain table data, so git ignores them. Table data must never be committed, and this repo is public.

To erase pre-prod and start clean (**this deletes all pre-prod data**):

```powershell
docker compose rm -sf preprod
docker volume rm trading-db_preprod_data
powershell -ExecutionPolicy Bypass -File .\scripts\setup.ps1
```

To load a backup into a newly created, empty database:

```powershell
docker compose exec preprod pg_restore -U postgres -d trading --no-owner --role=trading_owner --exit-on-error /backups/preprod.dump
```

## Protect prod from test writes

Each database carries a label, `environment=preprod` or `environment=prod`. Any test that writes must read it first and stop unless it says `environment=preprod`:

```sql
SELECT shobj_description(oid, 'pg_database')
FROM pg_database WHERE datname = current_database();
```

The passwords also differ, so a pre-prod password cannot open prod.

## Move to a cloud host later

1. Set `TRADING_ENVIRONMENT`, `TRADING_OWNER_PASSWORD`, `TRADING_APP_PASSWORD` and `TRADING_READONLY_PASSWORD`, then run `db/sql/setup.sql` with `psql` as the host's admin user.
2. Load a backup with `pg_restore --no-owner --role=trading_owner`.
3. Change the address the apps use.

The admin user needs permission to create roles and databases, but not superuser, which managed hosts do not give out. This was tested on a second PostgreSQL 18 server with such a user. It has not been tested on a real cloud host. See the [hosting comparison](https://github.com/ashes-asimware/trading-db-migrate/pull/1) for the options.

## Why it is built this way

- **PostgreSQL 18, not 19.** Version 19 came out in November 2026, but [Amazon RDS offers it only as a preview](https://docs.aws.amazon.com/AmazonRDS/latest/PostgreSQLReleaseNotes/postgresql-versions.html). [Neon](https://neon.com/docs/postgresql/postgres-version-support) and RDS both run 18.7, the version used here. PostgreSQL 18 is [supported until November 2030](https://www.postgresql.org/support/versioning).
- **Two servers, not two databases on one server.** Pre-prod can be erased, restarted or overloaded without touching prod.
- **Reachable only from this PC.** The ports are bound to `127.0.0.1`, so other computers on the network cannot connect.
- **The same sorting everywhere.** The database uses PostgreSQL's built-in `C.UTF-8` locale. Its order does not depend on the operating system, and it is fast. It is case-sensitive and sorts `B` before `a`. SQL Server databases are often case-insensitive, so check the source's collation during the schema comparison. Columns that need it can use a case-insensitive collation, but changing the whole database means recreating it.
- **UTC.** Times are shown in UTC unless an app asks for another zone.
- **Memory.** Each server reserves 512 MB for its cache. Change this in `compose.yml` once the data size is known.

## Updates

- **Minor (18.7 to 18.8):** back up, change the image version in `compose.yml`, then run the setup script again.
- **Major (18 to 19):** back up, create a new empty server on the new version, and restore into it. A newer major version cannot open the old storage. `db/sql/verify.sql` also checks for version 18, so update that line.

## Problems

- **"Docker is not running":** start Docker Desktop and try again.
- **"password authentication failed" after `.env` changed:** put the original `.env` back. For pre-prod, you can erase it and start clean instead.
- **A check fails right after the first start:** look at `docker compose logs preprod`. If setup stopped halfway, erase pre-prod and start clean.
