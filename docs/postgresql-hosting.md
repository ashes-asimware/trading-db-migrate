# PostgreSQL hosting: options and recommendation

Prices checked on 2026-12-27. They are in US dollars before tax. AWS prices are for US East (N. Virginia).

## Recommendation

**Use Neon's Free plan.** The source database uses 444 MB, which fits under the plan's 1 GB limit. Move to Neon's pay-as-you-go Launch plan if the database outgrows 1 GB or the website keeps it active most of the day.

- **Cost:** Free costs nothing for up to 1 GB. Launch has no monthly minimum. A 5 GB database active 100 hours a month costs about $4.40.
- **Fit with the website:** Cloudflare documents connecting Neon to Pages through Hyperdrive, its connection pooler, which is also free up to 100,000 queries a day.
- **Low lock-in:** Neon runs PostgreSQL 14 to 19, so the database can move to RDS or back to Docker with `pg_dump` and `pg_restore`.

Nothing needs to be bought or created yet. Development and testing stay on the local Docker container.

**What would change this:** website traffic, which is not known yet. If the website keeps the database active around the clock, Amazon RDS costs slightly less than Neon Launch. See [Effect of database size](#effect-of-database-size).

## Options compared

| Option | Monthly cost | Storage included | Main catch |
| --- | --- | --- | --- |
| [Neon Free](https://neon.com/pricing.md) | $0 | 1 GB per project | 100 compute-hours a month, then the database is suspended until the next month |
| [Neon Launch](https://neon.com/pricing.md) | $0.106 per compute-hour + $0.35 per GB | None, pay per GB | Storage costs about three times as much per GB as RDS |
| [Aiven Free](https://aiven.io/docs/products/postgresql/concepts/pg-free-tier) | $0 | 1 GB | 20 connections; may be powered off when inactive |
| [Supabase Free](https://supabase.com/pricing.md) | $0 | 500 MB | Paused after 1 week without activity; no backups |
| [Supabase Pro](https://supabase.com/pricing.md) | From $25 | 8 GB, then $0.125 per GB | Pays for login, file storage and API features this project may not use |
| [Lightsail database](https://aws.amazon.com/lightsail/pricing) (AWS) | $15 | 40 GB | [PostgreSQL 16 at the newest](https://docs.aws.amazon.com/lightsail/latest/userguide/amazon-lightsail-choosing-a-database.html); no data encryption on the $15 plan |
| [RDS db.t4g.micro](https://aws.amazon.com/rds/postgresql/pricing) (AWS) | About $17.60 | 20 GB (the minimum), then $0.115 per GB | Billed around the clock; 1 GB of memory |
| [Aurora Serverless](https://aws.amazon.com/rds/aurora/pricing) (AWS) | $0.12 per capacity-unit-hour + $0.10 per GB + I/O | None, pay per GB | [About 15 seconds to wake](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-serverless-v2-auto-pause.html); about $44 if it never pauses |
| [Oracle Always Free server](https://docs.oracle.com/en-us/iaas/Content/FreeTier/resourceref.htm) | $0 | 200 GB | You run PostgreSQL yourself; Oracle can reclaim servers it considers idle |
| [Hetzner CX23 server](https://docs.hetzner.com/general/infrastructure-and-availability/price-adjustment/) | $6.49 without an IPv4 address | Not checked | You run PostgreSQL yourself; Germany or Finland only |

The RDS figure is $11.68 for the instance, $2.30 for 20 GB of storage and $3.65 for a [public IPv4 address](https://aws.amazon.com/blogs/aws/new-aws-public-ipv4-address-charge-public-ip-insights/). Instance, storage and Aurora rates come from the [AWS price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonRDS/current/us-east-1/index.csv) published on 2026-12-18.

**An existing AWS account probably gets no free database.** The [current free tier](https://aws.amazon.com/rds/free) is for new customers. Accounts opened before July 15, 2025 had 12 free months, which have now ended.

### Why not the others

- **Self-managed servers** are the cheapest for a large database, but patching, backups and recovery become your job.
- **Supabase** is worth $25 a month only if the website will use its built-in login, file storage or APIs.
- **Aurora** wakes too slowly for a website, and keeping it awake costs more than RDS.
- **Lightsail** is a reasonable fixed price, but its newest PostgreSQL version is older than on Neon or RDS.

## Effect of database size

The source database was measured on 2026-12-27 at 444 MB used. One backup table accounts for 371 MB of that, so leaving it out would bring the database down to about 73 MB. The size in PostgreSQL may differ. The only activity visible in the source, in statistics going back to 2026-12-22, looks like one nightly load.

Estimated monthly cost:

| Database size | Neon, active 100 hours | Neon, always active | RDS db.t4g.micro | Supabase Pro | Best choice |
| --- | --- | --- | --- | --- | --- |
| Up to 1 GB | $0 (Free) | $19.70 | $17.63 | $25.00 | Neon Free |
| 5 GB | $4.40 | $21.10 | $17.63 | $25.00 | Neon Launch |
| 20 GB | $9.65 | $26.35 | $17.63 | $26.50 | Neon Launch |
| 50 GB | $20.15 | $36.85 | $21.08 | $30.25 | Neon or RDS, about equal |
| 100 GB | $37.65 | $54.35 | $26.83 | $36.50 | RDS |

Assumptions:

- Neon runs at its smallest size, 0.25 of a compute unit. Heavy queries scale it up and cost more.
- Neon's optional restore history ($0.20 per GB of changes) is left out.
- RDS stays on 1 GB of memory. A busy 50 to 100 GB database may need db.t4g.small, which adds $11.68 a month.

**Activity matters as much as size.** Neon stops charging for compute after 5 idle minutes. At 5 GB, it costs less than RDS until the database is active about 600 hours a month, out of 730.

**Neon Free covers about 400 active hours a month** at the smallest size. A website that queries the database around the clock would use that up in about 17 days, and the database would then be suspended. Move to Launch before the website goes live if traffic is steady.

## Connecting the website and Python apps

- **Website:** use Cloudflare [Hyperdrive](https://developers.cloudflare.com/hyperdrive/platform/pricing/index.md), which [Pages Functions support](https://developers.cloudflare.com/pages/functions/bindings/). Give it Neon's [direct connection string](https://developers.cloudflare.com/hyperdrive/examples/connect-to-postgres/postgres-database-providers/neon/), not the pooled one.
- **Python apps:** connect with a standard PostgreSQL driver such as `psycopg`. Keep the connection string in an environment variable, so changing host needs no code change.
- **Waking up:** the first query after an idle period waits [a few hundred milliseconds](https://neon.com/docs/connect/connection-latency). Apps should retry a dropped connection.
- **Access:** give the website its own database role with only the permissions it needs, separate from the Python apps.

Hosting the live database on a home PC is also possible, using [Cloudflare Tunnel with Hyperdrive](https://developers.cloudflare.com/hyperdrive/configuration/connect-to-private-database-vpc/). It is in beta, and the website would lose its data whenever the PC is off, so it suits testing only.

## Keeping the database portable

- **Use PostgreSQL 18 in Docker.** It is [Neon's default](https://neon.com/docs/postgresql/postgres-version-support), and [RDS supports it](https://aws.amazon.com/about-aws/whats-new/2025/11/amazon-rds-postgresql-major-version-18/).
- **Avoid what managed hosts restrict.** [Neon](https://neon.com/docs/reference/compatibility) has no superuser access or tablespaces, and it does not keep unlogged tables across restarts.
- **Schedule jobs outside the database.** A database that sleeps when idle may miss jobs scheduled inside it.
- **Take your own backups.** Neon Free keeps only 6 hours of history. Run `pg_dump` nightly to separate storage.

## Not yet checked

- The database's size once loaded into PostgreSQL, and how fast it grows.
- How many hours a day the website will keep the database active.
- Whether Hyperdrive's open connections stop Neon from going idle. Test this before relying on the 100-hour estimates.
- Prices outside US East.
