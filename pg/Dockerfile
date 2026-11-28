FROM pgsty/mc:RELEASE.2026-11-12T00-00-00Z AS mc

FROM postgres:18
RUN apt-get update \
 && apt-get install -y --no-install-recommends pgbackrest \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /var/lib/pgbackrest /var/log/pgbackrest /var/spool/pgbackrest \
 && chown postgres:postgres /var/lib/pgbackrest /var/log/pgbackrest /var/spool/pgbackrest \
 && chmod 750 /var/lib/pgbackrest
COPY --from=mc /usr/bin/mc /usr/local/bin/mc
COPY pgbackrest.conf /etc/pgbackrest/pgbackrest.conf
