# Changelog
All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]
### Added
- `postgresql_maximum_pool_size` sets the size of the pool of connections of Nexus to PostgreSQL (`maximumPoolSize`
  in `nexus-store.properties`); unset, Nexus 3.98 opens 100
- The task `nexus::migrate_h2_to_postgresql` runs Sonatype's database migrator against a stopped Nexus, with the
  checks a migration needs (Nexus stopped, the H2 file present, a Java the migrator runs on, the `public` schema
  by default, 0 skipped records; the password in a password file of the run, never on the command line), and the
  README's section on migrating from H2: the order with the module's `postgresql_*` parameters, and what the
  migration does not carry over: the EULA's acceptance and the mandatory telemetry acknowledgement

### Fixed
- The service unit counts Java's exit status 143 (stopped by SIGTERM) as a success: after `systemctl stop nexus`,
  the unit is `inactive`, not `failed`

## [6.0.0]
### Breaking changes
- A change Nexus refuses fails the resource and the run (it was logged, and the run reported a successful change)
- The class `nexus` collects every rest api type to order it after the service and the managed admin user: the
  virtual resources of these types are realized
- The users other than the managed admin are applied after their roles: a role of the catalog in
  `nexus::config::admin::roles` makes a dependency cycle (the admin's roles must be built-in ones, like `nx-admin`)
- The secrets Nexus does not return (the password of a remote, the smtp and LDAP bind passwords, the `secrets` of a
  setting, a blobstore, a capability or a repository, the secret of a webhook) are compared with the ones the module
  sent last, recorded as a keyed digest in `<vardir>/nexus/sent_secrets.json`: a rotated secret is sent at the next
  run. The first run after the upgrade sends every such secret once, as there is no record yet
- `nexus_user` no longer defaults `status` to `active` nor `roles` to `nx-anonymous` on an existing user: a
  manifest that leaves them out no longer enforces them, so a user disabled by hand stays disabled, and roles
  changed by hand stay as they are. Upgrading: set `status => 'active'` and `roles` on the users whose status and
  roles Puppet must keep enforcing (a new user is still created `active`, with `nx-anonymous` when it has no roles)
- `nexus_repository` declared directly with the format alpine, apt or terraform: the signing block (`alpineSigning`,
  `aptSigning`, `terraformSigning`) goes in `secrets`, not in `attributes`. Nexus returns the private key, which is now
  kept out of the attributes it reads: a signing block left in `attributes` is still sent, but no longer compared, so a
  new key is sent only with the next change of another setting. Upgrading: move the block to `secrets`. Secrets
  without a signing block leave the key Nexus holds unmanaged; a signing block without a key removes it

### Added
- `nexus_cleanup_policy` type: cleanup policies (public rest api of the pro edition, endpoint of the web interface otherwise)
- `nexus_task` type: scheduled tasks, manual or on a cron schedule (needs `POST /v1/tasks`)
- `nexus_ldap_server` type: LDAP server connections
- `nexus_truststore_certificate` type: certificates of the Nexus truststore
- `nexus::config::realms`: the active security realms, in order
- `nexus::resource::repository::go::proxy` and `nexus::resource::repository::composer::proxy`
- `docker_path_enabled` in the docker repository defined types, `storage_latest_policy` in `docker::hosted`
- `nexus_privilege` type: custom privileges (application, repository-admin, repository-content-selector,
  repository-view, script, wildcard)
- `nexus_content_selector` type: content selectors, for privileges narrowed to some content
- `nexus::resource::repository::raw::proxy`
- `soft_quota` in `nexus::resource::blobstore::file`
- `nexus_routing_rule` type, and `routing_rule` in the proxy repository defined types
- `nexus::resource::repository::raw::group`
- `nexus_capability` type, and `nexus::config::base_url` for the base url
- `nexus_eula` type and `nexus::config::eula`: accept the end user license agreement of the community edition (off by default)
- `nexus_telemetry_acknowledgement` type and `nexus::config::telemetry` (off by default)
- `nexus::config::http`: the outbound http client (forward proxy, hosts reached without it, timeout, retries)
- `nexus::config::ssrf_protection`: the private addresses Nexus may connect to
- `nexus::config::secrets` and the `nexus_secrets_key` type: a key of its own to encrypt the stored secrets
- `nexus_setting` takes `secrets` (sent, never shown) and `unordered` (lists compared in any order)
- `nexus_repository_webhook` type: the webhooks of a repository (like a docker image pushed)
- `nexus::config::vmoptions`: the heap and the direct memory of the Java virtual machine
- `nexus_repository`, `nexus_blobstore` and `nexus_capability` take `secrets` too
- `previous_password` in `nexus::config::admin`: the admin password can be changed (Puppet logs in with the previous
  one until Nexus has the new one); the transport tries the configured, the previous and the initial password
- The `Nexus::Authentication` and `Nexus::Proxy` data types: credentials that may be given as a whole `Sensitive`
- `compact_cron` in `nexus::resource::blobstore::file`: a "Compact blob store <name>" task on that schedule,
  removed before the blobstore
- `roles` in `nexus::config::anonymous`: the roles of the anonymous user (at least one), so what anonymous reads
  (no password needed); its documentation says why `user_id` should stay `anonymous` (Docker's classic image
  store). The user is not contained in `Class['nexus']`, so its roles may be applied after that class
  (`require => Class['nexus']`)
- README: upgrading Nexus, an LDAP example for directories with `memberOf` (like LLDAP), the Nexus versions tested
- `nexus::resource::repository::alpine::hosted`, `alpine::proxy` and `alpine::group`, with the RSA key Nexus signs
  the indexes with (required by the proxy and the group, optional for the hosted repository), and its passphrase,
  both `Sensitive` only
- `nexus::resource::repository::terraform::hosted` (with the PGP key Nexus signs with and its passphrase, both
  `Sensitive` only), `terraform::proxy` and `terraform::group` (`terraform_require_authentication`; Nexus 3.98 keeps it
  false on a proxy, so the proxy does not take it)
- `authentication_bearer_token` (`Sensitive`, sent but never shown) and `authentication_preemptive` in
  `terraform::proxy` (the other proxy defined types take neither: Nexus 3.98 takes preemptive for a few formats only)

### Changed
- `metadata.json`: version 6.0.0, `puppetlabs/stdlib` below 11, `puppet/archive` below 10 and `puppet/extlib` below 9
  (the specs run with stdlib 10.2.0, archive 9.0.0 and extlib 8.5.0), Debian 13
- Every example of the reference has a title
- `nexus_repository` and `nexus_blobstore` compare only the attributes set in the manifest: fields added
  to the rest api answers by newer Nexus versions, and credentials Nexus never returns, no longer report a
  change on every run
- The repository defined types apply the cleanup policies they name first (Nexus refuses an unknown one)
- `npm::proxy` and `pypi::proxy` send `removeQuarantinedVersions` along with `removeQuarantined`
  (renamed by newer Nexus versions)
- `npm::hosted` and `raw::hosted` send the write policy in upper case, as Nexus returns it, and accept it in upper case
- `nexus_setting` accepts a list as attributes (like the active realms)
- `nexus_role` is applied after the `nexus_privilege` and `nexus_role` resources it names, and after the
  `nexus_repository` whose own privileges (`nx-repository-view-<format>-<repository>-<action>`, `nx-repository-admin-...`)
  it names
- `nexus_user` needs the password, the names and the email address to create a user only: an existing user is
  managed without them (a password left out is not managed). A status or roles left out are no longer forced to
  `active` and `nx-anonymous` on an existing user (see Breaking changes). The password is not compared when Nexus
  has the user disabled and the manifest gives no status
- `nexus_repository` is applied after the blobstore, the routing rule and the group members it names; a blobstore
  being removed is removed after the repositories
- `nexus_user` is applied after the `nexus_role` resources it names; the users other than the managed admin no
  longer come before the settings, blobstores and repositories (a user whose role names a repository could
  not be created)
- Every rest api resource is applied after the Nexus service and the managed admin user (`nexus_secrets_key`
  before the admin user); the collectors that order them realize the virtual resources of these types
- `nexus_repository` is applied after the cleanup policies it names, also when it is declared directly
- `nexus_repository` keeps the signing key Nexus returns for an alpine, an apt or a terraform repository (the private
  key) out of the attributes, so out of the logs and the reports, and compares it as a secret: a new key in the
  manifest is sent at the next run, a signing block without a key removes it, and secrets without a signing block
  leave it unmanaged; its passphrase, which Nexus does not return, is compared with the one last sent (see Breaking
  changes)
- On a new node, the first run no longer fails before the device configuration is written: the providers
  reach the rest api at their first read or change (a `--noop` run, which writes no file, still cannot reach it)
- `docker::proxy` (like the new go, composer and raw proxies) takes the password of the remote as `Sensitive`, and
  sends it without showing it
- `nexus_repository` compares the cleanup policies of a repository in any order
- `nexus_user` never shows the password in the logs and reports, also when it is not given as `Sensitive`
- `nexus::config::device` writes the credentials file of the rest api itself, `Sensitive`: the admin password
  given as `Sensitive` is no longer in clear in the catalog
- A change Nexus refuses fails the resource (it was logged, and the run reported a successful change)
- `puppet resource` lists every resource of a type (but `nexus_setting`, whose resources are endpoints)
- `nexus::config::email` sends the password without showing it, and sends an empty username as null
- A `nexus_cleanup_policy` being removed is removed after the repositories of the catalog (but a present one that
  still names it)
- `nexus_task` needs `type` only for a present task: a task is removed by its name alone

### Fixed
- The PostgreSQL datastore (`manage_datastore` with the `postgresql_*` parameters): the connection was written with
  `file_line` into `<install_root>/nexus-<version>/etc/fabric/nexus-store.properties`, a file Nexus does not read, with
  the password in clear in the catalog and the mode of the file unmanaged. It is now set in
  `<work_dir>/etc/fabric/nexus-store.properties` by the new `nexus_store_properties` type, which compares the file by
  its values (Nexus writes it again at every start, mode 0664 in 3.98), the file 0600 in a directory 0700, and Nexus
  is restarted on a change of the connection only; `postgresql_password` accepts a `Sensitive`;
  the file in the version directory is removed. The parameters no longer say "Pro only"
- The transport honours `protocol` (https, with the certificate authorities of the system beside Puppet's) and `uri`
  (a Nexus under a context path) of the device's connection: every request went to `http://<address>:<port>/service/rest/`
- `nexus_blobstore`: a blobstore was never created and attribute changes were never applied
  (the custom comparison tested the resource title instead of the property)
- `nexus_blobstore`: the S3 secret access key (and an Azure account key) no longer report a change
- `nexus_blobstore`: a path inside the Nexus blobs directory, which Nexus returns relative, no longer reports a change
- `nexus_role`: privileges and roles listed in another order than the one Nexus returns no longer report a change
- `nexus_user`: roles listed in another order than the one Nexus returns no longer report a change
- `nexus_user`: a user declared with a Sensitive password was created with a wrong one; the password check no
  longer changes the password while comparing (it did in a noop run too)
- `nexus::config::email`: the smtp password was shown in the change and reported a change on every run
- `nexus_setting`: an empty text that Nexus returns as `''` (older versions) equals the null that newer versions
  return: the email setting no longer reports a change on every run, nor fails after an upgrade with a refused
  default host
- `nexus_role`: reads only the roles of Nexus (source default): the groups of an LDAP server, which Nexus
  also lists as roles, made the role that maps a group (named like it) fail with "not found"
- `nexus::package`: an extraction that failed halfway (like on a full disk) left a partial version directory that
  the next run took as installed, switching the service to it and restarting Nexus on a broken install. The
  archive is extracted into a staging directory and moved into place once complete; an existing install is not
  extracted again
- `nexus::purge_default_repositories`: the default repositories, removed in `Class['nexus']`, were ordered after every
  blobstore and setting, so a blobstore or a setting applied after that class (`require => Class['nexus']`) made a
  dependency cycle. A repository being removed now needs only the rest api (and still comes before the blobstores
  being removed)
- `nexus_user`: `external_roles` given to a local user (source `default`) are refused, also in a noop run: Nexus
  (3.98.3) adds them to the roles of the user. A local user is created and updated with no external roles
- `nexus_repository`: a refused update no longer invalidates the cache of the repository before failing; a refused
  cache invalidation or index rebuild is reported as a warning (it was silent); an update that only sends the secrets
  again schedules no index rebuild
- `nexus_user` reads the local users only (`?source=default`): every run queried each LDAP server for its users,
  and an LDAP user with the id of a local one (like an LDAP `admin`) was read too, the one Nexus listed first being
  compared. A user of another source the catalog names is looked up by its id; a local user whose id only an LDAP
  user has is created
- `nexus::config::ssrf_protection` is applied before the other settings, the LDAP servers, the capabilities and the
  webhooks: an smtp host it allows (the README's example) was refused at the first run and set at the second
- `nexus_ldap_server` with `use_trust_store` is applied after the `nexus_truststore_certificate` resources of the
  catalog (Nexus refuses a server whose certificate it cannot check)
- `nexus_role`: a role is created with the keys of the rest api (camelCase, without `readOnly` and `source`), and an
  update sends the attributes the manifest leaves out as Nexus has them: a description left out was cleared

## [5.0.1]
### Changed
- API requests to manage resources now prefer given credentials instead of nexus password file
- `nexus::plugin::composer` disables sonatype composer plugin on version 3.75+

## [5.0.0]
### Added
- Support for Debian 12

### Changed
- Handle >= 3.80.0 nexus versions
- PDK version to 3.4.0

### Removed
- Removed deprecated `npm_remove_non_cataloged` in `nexus::resource::repository::npm::proxy`
- Support for CentOS 7
- Support for RedHat 7
- Support for Debian 9
- Support for Debian 10
- Support for Ubuntu 16.04
- Support for Ubuntu 18.04

## [4.1.1]
### Changed
- Handle >= 3.78.0 nexus versions

## [4.1.0]
### Added
- Add parameter for postgresql datastore

### Changed
- Handle >= 3.71.0 nexus versions
- Allow puppet/extlib < 8.0.0

## [4.0.0]
### Added
- Extended test suite to puppet 8
- Add docker subdomain connector parameter
- `nexus::resource::repository::rubygems::proxy` to manage rubygems proxy repositories
- `nexus::resource::repository::raw::hosted` to manage raw hosted repositories
- `nexus::resource::repository::pypi::proxy` to manage pypi proxy repositories
- `cleanup_policy_names` added to all repository types
- Option to install nexus by package
- Option to set java runtime version (nexus >= 3.67.0-03)

### Changed
- PDK version to 3.0.0
- Codestyle adjustmensts

### Removed
- Support for end of life puppet 6

## [3.5.0]
### Added
- `docker_subdomain` in `nexus::resource::repository::docker::proxy`
- `docker_proxy_cache_foreign_layers` in `nexus::resource::repository::docker::proxy`
- `docker_proxy_foreign_layer_url_whitelist` in `nexus::resource::repository::docker::proxy`

### Changed
- Changes by `pdk update`
- Changes by `pdk validate -a`
- Updated `README.md` to reflect current module usage

### Removed
- Unused `npm_remove_non_cataloged` in `nexus::resource::repository::docker::proxy`
- Unused `npm_remove_quarantined` in `nexus::resource::repository::docker::proxy`

## [3.4.0]
### Added
- `nexus::resource::repository::yum::hosted` to manage yum hosted repositories
- `nexus::resource::repository::yum::proxy` to manage yum proxy repositories

### Changed
- Updated module dependencies
- `nexus::config::admin::password` changed to allow `Sensitive` datatype
- `nexus::resource::repository::apt::proxy` to allow http urls

## [3.3.0]
### Added
- Invalidate cache on changes of repository types `group` and `proxy`
- Rebuild index on changes of repository types `hosted` and `proxy`
- `nexus::resource::repository::docker::group` to manage docker group repositories
- `nexus::resource::repository::docker::hosted` to manage docker hosted repositories
- `nexus::resource::repository::docker::proxy` to manage docker proxy repositories

## [3.2.0]
### Added
- `nexus::manage_api_resources` to setup configuration to connect to nexus repository manager rest api
- `nexus::purge_default_repositories` to remove default maven and nuget repositories
- `nexus::config::email` to configure email settings
- `nexus::config::anonymous` to configure an anonymous access
- `nexus::config::admin` to configure administrator account
- `nexus::resource::blobstore::file` to manage blobstores of type file
- `nexus::resource::repository::apt::proxy` to manage apt proxy repositories
- `nexus::resource::repository::npm::group` to manage npm group repositories
- `nexus::resource::repository::npm::hosted` to manage npm hosted repositories
- `nexus::resource::repository::npm::proxy` to manage npm proxy repositories

### Changed
- `nexus::config` moved to `nexus::config::properties`
- systemd service file adjusted to wait until nexus repository manager finished startup

## [3.1.0]
### Added
- `nexus::plugin::composer` to install composer (php) repository plugin

## [3.0.0]
### Added
- `REFERENCE.md` generated by `puppet strings generate --format markdown --out REFERENCE.md`
- `purge_old_installation` to delete old Nexus Repository Manager installations
- `~/.java/.userPrefs` creation to prevent `Couldn't flush user prefs`-error

### Changed
- Variable names in `init.pp` no longer contain `nexus` as it's already the module name.
- User and group creation moved to `user.pp`
- Default installation path changed from `/srv` to `/opt/sonatype`
- Default bind address changed from `0.0.0.0` to `127.0.0.1`

### Removed
- Support for Nexus Repository Manager 2

## [2.0.0]
### Added
- Add proper data types for module parameter

### Changed
- Http download urls to https
- `params.pp` pattern to hiera lookup
- Change nexus_port from data type string to integer (Stdlib::Port)

### Removed
- `version` parameter from `nexus::service` class as it is not used
- `md5sum` parameter from `nexus` class as it is not used (checksum source depends on download url)
- Nexus Repository Manager 2 example - next major version will drop support for that version
- Support for end of life puppet versions

## [1.9.2]
### Added
- Allow proxy use to download the archive

## [1.9.1]
### Added
- Set file recurse variable for nexus_home_real

## [1.9.0]
### Added
- Updated [README.md](README.md)
- Dropped end of life distributions
- Updated module dependencies
- Extended test suite to puppet 7
- Fix too wide match strings - [issue #8](https://github.com/puppets-epic-show-theatre/puppet-nexus/issues/9)
- Changes by `pdk update`

## [1.8.0]
### Changed
- Replaced obsolete `puppet/wget` module by [puppet/archive](https://github.com/voxpupuli/puppet-archive)
- Nexus artifact downloads get always validated against published md5 sum - md5sum parameter is currently getting ignored

## [1.7.5]
### Added
- `.sync.yml` for `pdk update`

### Changed
- Extended test suite to puppet 5 and puppet 6
- Fix test suite
- Updated README.md and metadata.json

## [1.7.4]
### Changed
- Replaced obsolete `maestrodev/wget` module by [puppet/wget](https://github.com/voxpupuli/puppet-wget)
- Initial `pdk convert` changes
- Adjust module requirements in [metadata.json](metadata.json)

## [1.7.1]
### Added
- Support for validating the md5 checksum of the Nexus package file. https://github.com/hubspotdevops/puppet-nexus/pull/80

## [1.7.0]
### Added
- Support for CentOS and RedHat versions using systemd: https://github.com/hubspotdevops/puppet-nexus/pull/76

## [1.6.1]
### Added
- Support for older versions of Ubuntu: https://github.com/hubspotdevops/puppet-nexus/pull/70

## [1.6.0]
### Added
- Support for Ubuntu https://github.com/hubspotdevops/puppet-nexus/pull/67

## [1.5.0]
### Added
- Support for Puppet 4.5.2 https://github.com/hubspotdevops/puppet-nexus/pull/65

## [1.4.0]
### Added
- Support for Nexus 3
- Support for Debian 8

## [1.3.1]
### Changed
- Fix the location of the Nexus work directory if $nexus_work_dir is not passed in.

## [1.3.0]
### Added
- Make $nexus_work_dir configurable instead of using "${nexus_root}/${nexus::params::nexus_work_dir}" (/srv/sonatype-work)
- Make managing owner and perms of $nexus_work_dir configurable.
  - installations with large repos can turn this off to prevent overconsumption of resources.
  - This has been requested for ages.
- Add rudimentary spec tests

### Changed
- Updated download location of package.
- Set 'run_as_user' for service status to $nexus_user.  A bug from 2.7 days appears to be gone.
