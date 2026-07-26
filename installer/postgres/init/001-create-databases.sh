#!/bin/sh
set -eu

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-SQL
  CREATE DATABASE smartprofile;
  CREATE DATABASE smartassessment;
  CREATE DATABASE smartexam;
  CREATE DATABASE smartchat;
  CREATE DATABASE smarttrinity;
  CREATE DATABASE keycloak;

  CREATE USER smartprofile WITH PASSWORD '${SMARTPROFILE_DB_PASSWORD}';
  CREATE USER smartassessment WITH PASSWORD '${SMARTASSESSMENT_DB_PASSWORD}';
  CREATE USER smartexam WITH PASSWORD '${SMARTEXAM_DB_PASSWORD}';
  CREATE USER smartchat WITH PASSWORD '${SMARTCHAT_DB_PASSWORD}';
  CREATE USER smarttrinity WITH PASSWORD '${SMARTTRINITY_DB_PASSWORD}';
  CREATE USER keycloak WITH PASSWORD '${KEYCLOAK_DB_PASSWORD}';

  GRANT ALL PRIVILEGES ON DATABASE smartprofile TO smartprofile;
  GRANT ALL PRIVILEGES ON DATABASE smartassessment TO smartassessment;
  GRANT ALL PRIVILEGES ON DATABASE smartexam TO smartexam;
  GRANT ALL PRIVILEGES ON DATABASE smartchat TO smartchat;
  GRANT ALL PRIVILEGES ON DATABASE smarttrinity TO smarttrinity;
  GRANT ALL PRIVILEGES ON DATABASE keycloak TO keycloak;
SQL

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname smartprofile <<-SQL
  GRANT ALL ON SCHEMA public TO smartprofile;
SQL

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname smartassessment <<-SQL
  GRANT ALL ON SCHEMA public TO smartassessment;
SQL

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname smartexam <<-SQL
  GRANT ALL ON SCHEMA public TO smartexam;
SQL

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname keycloak <<-SQL
  GRANT ALL ON SCHEMA public TO keycloak;
SQL

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname smartchat <<-SQL
  GRANT ALL ON SCHEMA public TO smartchat;
SQL

psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname smarttrinity <<-SQL
  GRANT ALL ON SCHEMA public TO smarttrinity;
SQL
