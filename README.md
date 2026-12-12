# Sonatype Nexus Repository Manager 3 Puppet module
Install and configure Sonatype Nexus Repository Manager 3.

This module was forked from [hubspot/nexus](https://forge.puppet.com/hubspot/nexus).

## Requirements of this module
* Puppet 7 or 8 (the specs run on both)
* puppet/archive (< 10)
* puppet/extlib (< 9)
* puppetlabs/device_manager (< 5, for the resources managed through the rest api)
* puppetlabs/stdlib (< 11)

### Nexus versions
Tested against Nexus 3.88.0 and 3.98.3, Community Edition, on H2 and on PostgreSQL. The rest api resources need
the endpoints of the public rest api (`/service/rest/v1`) that these versions have; some settings exist on newer
versions only:

| Feature | Needs |
| --- | --- |
| `nexus_task` | `POST /v1/tasks` (creating a task through the rest api); 3.88 and 3.98 have it |
| `nexus_cleanup_policy` | the public endpoint of the Pro edition, else the one of the web interface (`/service/rest/internal`) |
| `nexus::config::ssrf_protection` | the `security/ssrf-protection` setting (tested on 3.98) |
| `nexus::config::eula` | the end user license agreement of the Community Edition; a version without it answers 404, which is tolerated |
| `nexus::config::telemetry` | the mandatory telemetry (3.97 and later); a version without it answers 404, which is tolerated |
| alpine and terraform repositories | the alpine and terraform formats (tested on 3.98) |

## Migration from pre 3.x versions of this module
With version 3.0.0 we changed the default installation path from `/srv` to `/opt/sonatype`.

To migrate your current installation you will have to put something like the following into your `role_nexus_server.pp`:

```puppet
  # shutdown the currently running service as we have to modify the operation system user
  exec { 'shutdown-running-service':
    command => '/usr/bin/systemctl stop nexus.service',
    onlyif  => [
      '/usr/bin/test -d /srv/sonatype-work',
      '/usr/bin/test ! -d /opt/sonatype/sonatype-work'
    ],
    before  => [
      Class['nexus::package'],
      Class['nexus::user']
    ],
  }

  # nexus::package will extract the archive which contains an empty work directory
  exec { 'remove-empty-work-directory':
    command => '/usr/bin/rm -rf /opt/sonatype/sonatype-work',
    onlyif  => [
      '/usr/bin/test -d /srv/sonatype-work',
      '/usr/bin/test -d /opt/sonatype/sonatype-work'
    ],
    before  => [
      Exec['move-work-directory-to-new-location']
    ],
    require => [
      Class['nexus::package'],
    ]
  }

  # move the old working directory to the new location
  exec { 'move-work-directory-to-new-location':
    command => '/usr/bin/mv /srv/sonatype-work /opt/sonatype/',
    onlyif  => [
      '/usr/bin/test -d /srv/sonatype-work',
      '/usr/bin/test ! -d /opt/sonatype/sonatype-work'
    ],
    require => [
      Class['nexus::package'],
      Exec['remove-empty-work-directory'],
    ],
    before  => Class['nexus::service'],
  }
```

## Usage
The following is a basic role class for building a nexus host. Adjust
accordingly as needed.

NOTE: you must pass version to `Class['nexus']`. This is needed for the
download link and determining the name of the nexus directory.

```puppet
class role_nexus_server {
  
  # puppetlabs-java
  # NOTE: Nexus requires
  class{ 'java': }
  
  class{ 'nexus':
    version => '3.42.0-01',
  }
  
  Class['java'] ->
  Class['nexus']

}
```

Valid versions and revisions can be picked from the [official page](https://help.sonatype.com/repomanager3/download/download-archives---repository-manager-3)

This module was tested with Nexus 3.88.0 and 3.98.3 (Community Edition, on a PostgreSQL datastore and on H2).

### PostgreSQL datastore
With `manage_datastore` and the `postgresql_*` parameters, the module writes the connection of Nexus to its
database in `<work_dir>/etc/fabric/nexus-store.properties`, the file Nexus reads, readable by the user of
Nexus only. Nexus writes this file again at every start, in a form of its own (and, in 3.98, with the mode 0664,
which the next run sets back to 0600 in a directory only that user reaches): it is compared by its values
(`nexus_store_properties`), and a change of the connection restarts Nexus. Give the password as `Sensitive` to keep it out of the
catalog PuppetDB stores. Moving an existing instance from H2 to PostgreSQL is a migration of the database
(Sonatype's database migrator), not only a change of this file.

```puppet
class { 'nexus':
  version             => '3.98.3-01',
  manage_datastore    => true,
  postgresql_jdbcurl  => 'jdbc:postgresql://db.example.com:5432/nexus',
  postgresql_username => 'nexus',
  postgresql_password => Sensitive('secret'),
}
```

Nexus 3.98 opens 100 connections to its database and keeps them open, idle, plus a few outside its pool: on a
PostgreSQL shared with other applications that is often most of `max_connections`. `postgresql_maximum_pool_size`
sets `maximumPoolSize` in the same file (40 gave 43 connections instead of 103; a change restarts Nexus).

### Migrating an existing instance from H2 to PostgreSQL
Moving a running Nexus to PostgreSQL is a migration of its database with Sonatype's database migrator
(`nexus-db-migrator-<version>.jar`, one per Nexus version), not only the parameters above. The task
`nexus::migrate_h2_to_postgresql` runs it with the checks below; the order matters:

1. Keep configuration management from starting Nexus during the window (`puppet agent --disable`), then stop
   Nexus cleanly (`systemctl stop nexus`: the log says "Executed H2 SHUTDOWN command") and copy
   `<work_dir>/db/nexus.mv.db` and `<work_dir>/etc/fabric/nexus-store.properties` aside (the way back).
2. Run the migrator against an empty database:

   ```shell
   bolt task run nexus::migrate_h2_to_postgresql --targets nexus.example.com \
     migrator=/var/tmp/nexus-db-migrator-3.98.3-01.jar java=/var/tmp/jdk-25-jre/bin/java \
     jdbc_url=jdbc:postgresql://db.example.com:5432/nexus username=nexus password=<secret>
   ```

3. Only then set `manage_datastore` and the `postgresql_*` parameters, enable the agent and run it: the module
   writes `nexus-store.properties` and restarts Nexus. Done before the migration, Nexus would start on the empty
   database, as a new installation.

What the task checks and what it found (Nexus 3.98.3-01, PostgreSQL 18):

- **The migrator needs a newer Java than Nexus bundles**: the one of 3.98.3 is built for Java 25 (class file 69)
  while Nexus ships Java 21. The task refuses a Java older than 25; give it one with `java`.
- **The schema** is `public` by default (`schema`): Nexus uses it when its `jdbcUrl` names none. The
  `currentSchema=nexus` of Sonatype's example fails ("no schema has been selected to create in") unless that schema
  exists.
- **Nexus must be stopped** (`service`, default `nexus`), and the H2 file present; the migrator runs as the owner of
  the work directory (`user`), answers its confirmation prompt, writes its log to `<work_dir>/log/db-migrator-*.log`,
  and the task fails unless it reports 0 skipped records.
- **The password stays off the command line**: the migrator's JDBC driver reads it from a password file of the run
  (`PGPASSFILE`, readable by `user` only, removed when the task ends), so `ps` never shows it.
- **The acceptance of the Community Edition's EULA is not migrated**: on PostgreSQL every download answers 403 until
  it is accepted again. Set `nexus::config::eula::accept: true` (harmless before, where it is already accepted): the
  module accepts it in the run that restarts Nexus.
- **Nor is the mandatory telemetry acknowledgement** (3.97+): `nexus::config::telemetry` acknowledges it again in
  the same run. What turns an instance read-only is not the acknowledgement but its telemetry uploads failing for
  too long (30 days in 3.98, see "Upgrading Nexus"). Both were reproduced on a fresh 3.98.3-01
  migrated with the task; the active realms, the anonymous access and the truststore came through. On a long-lived
  instance a truststore certificate was missing as well (not reproduced): run the agent right after Nexus starts on
  PostgreSQL, and check by hand what the module does not manage.
- The migrator filters the Quartz job of the "Repository Evaluation Scheduler" on purpose, and queues index rebuild
  tasks that run after the first start.
- The way back: stop Nexus, put the H2 `nexus-store.properties` back, start it (the migrator only reads the H2 file).
  Anything written while on PostgreSQL is lost.

### Nginx proxy
The following is setup for using the
[puppet/puppet-nginx](https://github.com/voxpupuli/puppet-nginx) module. Nexus
does not adequately support HTTP and HTTPS simultaneously.  Below forces
all connections to HTTPS.  Be sure to login after the app is up and head
to Administration -> Server.  Change the base URL to "https" and check
"Force Base URL".  The application will be available at:

https://${::fqdn}/

```puppet
  class{ '::nginx': }

  file { '/etc/nginx/conf.d/default.conf':
    ensure => absent,
    require => Class['::nginx::package'],
    notify => Class['::nginx::service']
  }

  nginx::resource::vhost { 'nexus':
    ensure            => present,
    www_root          => '/usr/share/nginx/html',
    rewrite_to_https  => true,
    ssl               => true,
    ssl_cert          => '/etc/pki/tls/certs/server.crt',
    ssl_key           => '/etc/pki/tls/private/server.key',
  }

  nginx::resource::location { 'nexus':
    ensure    => present,
    location  => '/',
    vhost     => 'nexus',
    proxy     => "http://${nexus::host}:${nexus::port}",
    ssl       => true,
  }
```

## Upgrading Nexus
Set the new `version`: Puppet downloads the archive, extracts it beside the running version, switches the
service to the new directory and restarts Nexus, which migrates its database as it starts. The archive is
extracted into a staging directory and moved into place once complete: an extraction that fails (like on a
full disk) is done again by the next run, and Nexus is not restarted on a partial install.

* Back up the database first. The migration is one-way: the previous version does not start on a migrated
  database.
* The Community Edition answers every client download and upload with HTTP 403 ("You must accept the End
  User License Agreement") until its end user license agreement is accepted: see `nexus::config::eula`. An
  upgraded instance keeps the state it had.
* From 3.97, the telemetry is mandatory: an administrator must acknowledge it (`nexus::config::telemetry`)
  and its uploads must succeed: after a grace period of failed uploads (30 days in 3.98), the instance becomes
  read-only.
  Nexus needs outbound HTTPS to `nxrm.telemetry.sonatype.com` (the uploads) and
  `license.telemetry.sonatype.com` (the signing key).
* `download_folder` defaults to the install root. That filesystem must hold the archive (about 525 MB for
  3.98) beside its extraction (about 675 MB) and the running version. Point `download_folder` to another
  filesystem if it is small; the archive is deleted once extracted.
* `purge_installations` (default true) deletes the directory of the previous version in the same run: no
  older install is left on disk to fall back to.

## Docker
To use nexus repository for docker you need to read the documentation for some additional config settings.
[Docker Repository Reverse Proxy Strategies](https://help.sonatype.com/repomanager3/nexus-repository-administration/formats/docker-registry/docker-repository-reverse-proxy-strategies)

```puppet
  nginx::resource::location { 'nexus':
    ensure    => present,
    location  => '/',
    locations => {
      'docker-v2' => {
        location => '/v2/',
        proxy    => "http://${nexus::host}:${nexus::port}/repository/docker-hosted/v2/",
      }
    },
    vhost     => 'nexus',
    proxy     => "http://${nexus::host}:${nexus::port}",
    ssl       => true,
  }
```
Keep in mind that pushing to docker group repository is a pro feature of nexus repository manager.

## Cleanup policies and tasks
A cleanup policy selects the components to delete; the repositories it applies to name it in
`cleanup_policy_names`. A cleanup policy, like any deletion, only marks the content as deleted: the
disk space comes back when the "Admin - Compact blob store" task runs on the blob store. The
`compact_cron` parameter of `nexus::resource::blobstore::file` manages that task, named
"Compact blob store <name>"; it is removed before the blobstore when the blobstore is `absent`. A cleanup
policy being removed is removed after the repositories that named it. The community edition has no public rest api for cleanup policies: the provider
then uses the endpoint of the Nexus web interface. Managing tasks needs a Nexus version whose rest
api can create them (`POST /v1/tasks`); `GET /v1/tasks/templates` lists the task types and their
properties.

```puppet
  nexus_cleanup_policy { 'proxy-unused':
    format            => '*',
    last_blob_updated => 30,
    last_downloaded   => 60,
  }

  nexus::resource::repository::docker::proxy { 'docker-hub':
    proxy_remote_url     => 'https://registry-1.docker.io',
    docker_http_port     => 8082,
    cleanup_policy_names => ['proxy-unused'],
  }

  nexus_task { 'Docker - delete unused manifests and images':
    type            => 'repository.docker.gc',
    frequency       => 'cron',
    cron_expression => '0 30 1 * * ?',
    properties      => { 'repositoryName' => '*', 'deployOffset' => 24 },
  }

  nexus::resource::blobstore::file { 'docker-hub':
    compact_cron => '0 0 2 * * ?',
  }

  # A task is removed by its name
  nexus_task { 'Old task':
    ensure => absent,
  }
```

## Security realms, LDAP and truststore
`nexus::config::realms` (included by `nexus::config` with `manage_api_resources`, set in Hiera) sets the active realms in order;
the others are deactivated. The Docker
bearer token realm is needed for anonymous docker pull, and `LdapRealm` for the users of an
LDAP server. Put `LdapRealm` after the local realm: Puppet logs in to the rest api as a local user.

The example below works with directories that list the groups of a user in a `memberOf` attribute, like
LLDAP: the `dynamic` group type reads that attribute. A connection over ldaps with `use_trust_store` needs
the certificate authority of the server in the Nexus truststore. With `ldap_groups_as_roles`, the members
of an LDAP group get the Nexus role whose id is the name of the group: a `nexus_role` named like the group
gives them its privileges and roles, here `nx-admin`.

```yaml
nexus::config::realms::active:
  - NexusAuthenticatingRealm
  - DockerToken
  - LdapRealm
```

```puppet
  nexus_truststore_certificate { 'Example Root CA':
    pem => file('profile/example-root-ca.pem'),
  }

  nexus_ldap_server { 'directory':
    protocol                     => 'ldaps',
    use_trust_store              => true,
    host                         => 'ldap.example.com',
    port                         => 636,
    search_base                  => 'dc=example,dc=com',
    auth_scheme                  => 'SIMPLE',
    auth_username                => 'uid=nexus,ou=people,dc=example,dc=com',
    auth_password                => Sensitive('secret'),
    user_base_dn                 => 'ou=people',
    user_object_class            => 'person',
    user_id_attribute            => 'uid',
    user_real_name_attribute     => 'cn',
    user_email_address_attribute => 'mail',
    ldap_groups_as_roles         => true,
    group_type                   => 'dynamic',
    user_member_of_attribute     => 'memberOf',
    require                      => Nexus_truststore_certificate['Example Root CA'],
  }

  # The members of the LDAP group nexus-admins
  nexus_role { 'nexus-admins':
    description => 'Members of the LDAP group nexus-admins',
    privileges  => [],
    roles       => ['nx-admin'],
  }
```

## Privileges, content selectors and roles
A role combines privileges. Next to the built-in privileges, `nexus_privilege` makes narrow ones:
the actions on one repository, on the content a `nexus_content_selector` picks in it, or on a part
of Nexus like the metrics. Nexus refuses a privilege naming a repository or a content selector that
does not exist, and a role naming a privilege or a role that does not exist: each is applied after
the resources it names, and a content selector being removed is removed after the privileges. A role
naming the privileges Nexus creates with a repository (`nx-repository-view-<format>-<repository>-<action>`,
`nx-repository-admin-...`) is applied after that `nexus_repository`, so the repository, the role and its
users can be added in one run. The privileges and the roles of a role are compared in any order.

```puppet
  # A CI job may push and pull the images under team/ in one docker repository, nothing else
  nexus_content_selector { 'team-images':
    description => 'The images under team/',
    expression  => 'format == "docker" and path =^ "/v2/team/"',
  }

  nexus_privilege { 'team-images-push':
    type             => 'repository-content-selector',
    format           => 'docker',
    repository       => 'docker-hosted',
    content_selector => 'team-images',
    actions          => ['browse', 'read', 'edit', 'add'],
  }

  nexus_role { 'team-ci':
    id         => 'team-ci',
    name       => 'team-ci',
    privileges => ['team-images-push'],
  }

  # A monitoring system may read the metrics only
  nexus_privilege { 'metrics-read':
    type    => 'application',
    domain  => 'metrics',
    actions => ['read'],
  }

  nexus_role { 'metrics-reader':
    id         => 'metrics-reader',
    name       => 'metrics-reader',
    privileges => ['metrics-read'],
  }
```

### What anonymous reads
Anonymous requests run as the user `nexus::config::anonymous::user_id`, with its roles. To narrow what
anonymous reads, keep the built-in `anonymous` user and give it other roles with
`nexus::config::anonymous::roles`: only its roles are managed, with no password (nobody logs in as
`anonymous`). Do not point `user_id` at another user: Nexus then refuses the anonymous Docker bearer
tokens (401), so Docker's classic image store (overlay2), which asks for such a token before a pull,
can no longer pull anonymously, even from a public proxy, while the clients that ask without a token
(the containerd image store) still can.

```yaml
nexus::config::anonymous::enabled: true
nexus::config::anonymous::roles:
  - anonymous-public
```

```puppet
  nexus_role { 'anonymous-public':
    privileges => [
      'nx-healthcheck-read',
      'nx-search-read',
      'nx-repository-view-docker-docker-hub-browse',
      'nx-repository-view-docker-docker-hub-read',
    ],
    roles      => [],
  }
```

## Raw repositories, routing rules and blobstore quotas
A raw proxy repository fetches a file from its remote on the first download and serves the cached
copy after that, like the release files of projects hosted on GitHub. A routing rule limits the
paths a proxy passes to its remote, and a raw group serves several raw repositories under one url.
A soft quota on a file blobstore turns the "Blob Stores Quota" status check unhealthy once it is
exceeded; Nexus keeps writing to the blobstore. Its limit is in bytes.

A repository is applied after the blobstore, the routing rule and the group members it names, and a
blobstore or a routing rule being removed is removed after the repositories: no `require` is needed.

```puppet
  nexus::resource::blobstore::file { 'github-releases':
    soft_quota => { 'type' => 'spaceRemainingQuota', 'limit' => 10737418240 },
  }

  nexus_routing_rule { 'github-projects':
    mode     => 'allow',
    matchers => ['^/prometheus/node_exporter/releases/download/.*'],
  }

  nexus::resource::repository::raw::proxy { 'github-releases':
    proxy_remote_url      => 'https://github.com',
    proxy_content_max_age => -1,
    routing_rule          => 'github-projects',
  }
  # https://nexus.example.com/repository/github-releases/<owner>/<project>/releases/download/<tag>/<file>

  nexus::resource::repository::raw::hosted { 'raw-hosted':
    storage_blob_store_name => 'github-releases',
  }

  nexus::resource::repository::raw::group { 'files':
    repositories            => ['raw-hosted', 'github-releases'],
    storage_blob_store_name => 'github-releases',
  }
```

## System settings
These classes are included by `nexus::config` (with `manage_api_resources`) and manage nothing until they
are given a value in Hiera:

* `nexus::config::base_url`: the public url of Nexus behind a reverse proxy (the `baseurl` capability,
  see `nexus_capability`).
* `nexus::config::eula`: accept the end user license agreement of the community edition, which answers
  every download and upload with 403 until it is accepted. Set `accept` only if you agree to
  [that agreement](https://links.sonatype.com/products/nxrm/ce-eula).
* `nexus::config::telemetry`: acknowledge the mandatory telemetry, which keeps the "Baseline Telemetry"
  status check unhealthy until it is acknowledged.

These classes are not included by `nexus::config` (once included, a setting changed in the web interface
is set back), and take effect on the Nexus versions that have the setting:

* `nexus::config::http`: the outbound http client of the proxy repositories (a forward proxy, the hosts
  reached without it, the timeout and the retries).
* `nexus::config::ssrf_protection`: the private and loopback addresses Nexus may connect to on behalf
  of a setting, like an smtp server on the local network. Allow an address or a host name one by one:
  Nexus 3.98 stores a range without applying it. The setting is applied before the other settings, the
  LDAP servers, the capabilities and the webhooks, so that they may name an allowed address in the same
  run: do not order `Class['nexus']` before this class.
* `nexus::config::secrets`: the key Nexus encrypts its stored secrets with, instead of its default key.
  Puppet writes the key file and the `nexus.secrets.file` property, restarts Nexus, then has it encrypt
  the stored secrets again with the key (`nexus_secrets_key`). To rotate it, move the current key to
  `previous_keys` and give a new `key_id` and `key`. Keep every key: the secrets stored with one cannot be
  read without it, a restored backup included. The run that changes the key file restarts Nexus:
  `nexus_secrets_key` waits for it to start again, and the other rest api resources come after it when
  `nexus::config` manages the admin user.

```yaml
lookup_options:
  nexus::config::secrets::key:
    convert_to: Sensitive
  nexus::config::secrets::previous_keys:
    convert_to: Sensitive
nexus::config::base_url::url: 'https://nexus.example.com'
nexus::config::http::http_proxy:
  host: 'proxy.example.com'
  port: 3128
nexus::config::http::https_proxy:
  host: 'proxy.example.com'
  port: 3128
nexus::config::http::non_proxy_hosts:
  - '*.example.com'
nexus::config::ssrf_protection::allowed_domains:
  - 'smtp.example.com'
nexus::config::secrets::key_id: 'key-2027'
nexus::config::secrets::key: ENC[PKCS7,...]
nexus::config::secrets::previous_keys:
  key-2026: ENC[PKCS7,...]
```

```puppet
  include nexus::config::http
  include nexus::config::ssrf_protection
  include nexus::config::secrets
```

## Webhooks and memory
A `nexus_repository_webhook` posts the events of a repository to a url: `component` (a component created,
updated or deleted, like an image pushed to a docker repository) and `asset`. With a secret, the JSON body is
signed with HMAC-SHA1 in the `X-Nexus-Webhook-Signature` header. A receiver on a private address must be allowed
in `nexus::config::ssrf_protection`. `nexus::config::vmoptions` sets the heap and the direct memory of the
Java virtual machine in `nexus.vmoptions`; a change restarts Nexus.

```puppet
  nexus_repository_webhook { 'docker-hosted images':
    repository => 'docker-hosted',
    events     => ['component'],
    url        => 'https://hooks.example.com/nexus',
    secret     => Sensitive('hmac-key'),
  }
```

```yaml
nexus::config::vmoptions::heap_min: '4g'
nexus::config::vmoptions::heap_max: '4g'
```

## Passwords
Nexus returns no password. The password of an active `nexus_user` is compared by logging in with it, and
set again when the login fails; the password of a disabled user is not compared. A password is needed to
create a user only: an existing user managed without one (like the built-in `anonymous`) keeps its password,
and a user is removed by its name alone. The bind password of a
`nexus_ldap_server`, the smtp password of `nexus::config::email`, the password of the http proxy and the
password of a proxy repository's remote (`authentication`) are sent with every change, and again when they
differ from the ones last sent (see below). The password of a `nexus_user` or of a
`nexus_ldap_server` is not shown in the logs, the debug output or the reports, also when the manifest does
not give it as `Sensitive`. Give every password as `Sensitive` all the same (in Hiera, `lookup_options`
with `convert_to: Sensitive`), and a hash holding one (the `authentication` of a proxy repository, a proxy
of `nexus::config::http`, `nexus::config::secrets::previous_keys`) as a whole `Sensitive`: only then is it
left out of the catalog, as PuppetDB stores it. The admin password reaches the rest api through a
credentials file the module writes the same way. A password property of a `nexus_capability` goes in its
`secrets`; one Nexus holds but the manifest does not give is kept. The credentials of an S3 or Azure
blobstore go in the `secrets` of its `nexus_blobstore`, which are sent but never shown.
The signing key of an alpine, an apt or a terraform repository is a private key Nexus does return: it goes in
`secrets` too, where it is compared (a new key in the manifest is sent at the next run) but never shown, and
its passphrase is sent like the other secrets. A signing block without a key removes the key Nexus holds;
`secrets` without a signing block leave it unmanaged. The alpine and terraform defined types take the key and its
passphrase as `Sensitive` only. The bearer token of a terraform proxy is `Sensitive` only too, sent but never
shown.

A secret Nexus does not return (a bind or smtp password, the password of a remote, a passphrase, a bearer token,
the `secrets` of a setting, a blobstore, a capability or a repository, the secret of a webhook) cannot be
compared with the one Nexus holds. After each change it sends, the module records a keyed digest (HMAC-SHA256)
of these secrets per resource, never the secrets themselves, in `<vardir>/nexus/sent_secrets.json` (Puppet's
state directory, readable by its owner only); a secret that differs from the one last sent is sent again at the
next run, alone if nothing else changed. A resource with no record yet (the first run after an upgrade from a
version without the record, or after the file is lost) has its secrets sent once. The record cannot see a secret
changed in the web interface: change it in the manifest instead.

To change the admin password, set the new one in `nexus::config::admin::password` and the current one in
`nexus::config::admin::previous_password` for the run that changes it: Puppet logs in with the previous
one until Nexus has the new one. Remove the previous one afterwards.

## Order of the resources
Every rest api resource is applied after the Nexus service, and after the admin user whose password
Puppet logs in with when `nexus::config` manages it, but `nexus_secrets_key`, which comes before the admin
user to wait for Nexus after a new key restarts it. Then each resource comes after what it names, as
Nexus refuses a name that does not exist: a repository after its blobstore, routing rule, cleanup
policies and group members; a privilege after its repository and content selector; a role after its
privileges, roles and the repositories whose privileges it names; a user after its roles; a task after the repository or blobstore its properties
name. What is removed goes the other way where Nexus refuses to remove what is in use: a blobstore, a
routing rule, a cleanup policy or a content selector after the resources that used it, a compact task
of `nexus::resource::blobstore::file` before its blobstore. No `require` is needed. The roles
of the managed admin user (`nexus::config::admin::roles`) must be built-in ones, like `nx-admin`: a role
of the catalog comes after the admin user. The class `nexus` collects the resources of these types to order
them, which realizes the virtual ones.

## Comparison of repository and blobstore settings
A repository or a blobstore is compared on the settings its defined type sets: the fields a newer
Nexus version adds to the rest api answers, and the credentials Nexus never returns, do not report a change.

## Errors
A change Nexus refuses fails the resource, and the run reports it (with `--detailed-exitcodes`, exit code 4
or 6): the message of Nexus is in the error.

## TODO
* Find a way to not require a version to be passed to Class['nexus']

## Authors
* Tom McLaughlin <tmclaughlin@hubspot.com>

## Copyright
Hubspot, Inc.
