# @summary Manage the key nexus repository manager encrypts its secrets with
#
# Nexus encrypts the secrets it stores (the bind password of an LDAP server, the credentials of a
# proxy repository, the smtp password...). Without a key of its own it uses a default key, the same
# in every installation, and reports the "Default Secret Encryption Key" status check as unhealthy.
# With a key, this class writes the key file (readable by the nexus user only) and the
# nexus.secrets.file property, restarts Nexus, then has Nexus encrypt the stored secrets again with
# the key (see nexus_secrets_key).
#
# To rotate the key, move the current one to previous_keys and give a new key_id and key: Nexus
# needs the previous keys to read the secrets stored with them, until they are encrypted again (and
# a restored backup needs them too). Keep every key: the secrets stored with it cannot be read without it.
#
# Changing the key file restarts Nexus: nexus_secrets_key waits for it to start again, and the other
# rest api resources come after it when nexus::config manages the admin user. Nexus reports the
# outcome of the re-encryption in its log only. Declare the class nexus before this one in the
# manifest (the order of the code, not a relationship: the key file notifies the service of class
# nexus, so Class['nexus'] -> Class['nexus::config::secrets'] would be a dependency cycle). This
# class is not included by nexus::config: include it, and set its parameters in Hiera. It needs the
# rest api device, which the class nexus declares with manage_config and manage_api_resources.
#
# @param key
#   The key, like 32 random bytes in base64 (openssl rand -base64 32), from encrypted Hiera data. A
#   String or a Sensitive: make it Sensitive (lookup_options convert_to) to keep it out of the catalog
#   PuppetDB stores; the key file is never shown either way.
# @param key_id
#   The name of the key. Use a new one with a new key: Nexus finds the key of a secret by its name, so
#   another value under the same name makes the secrets stored with the first one unreadable. Puppet
#   reports it (see nexus_secrets_key) but only once Nexus has the new key file.
# @param previous_keys
#   The keys used before, by name, kept in the key file. Give the whole hash as Sensitive (in Hiera,
#   lookup_options convert_to) to keep them out of the catalog PuppetDB stores.
# @param key_file
#   Where the key file is written: by default etc/secrets.json in the work directory of Nexus.
#
# @example In Hiera, the keys encrypted and Sensitive, after a rotation
#   lookup_options:
#     nexus::config::secrets::key:
#       convert_to: Sensitive
#     nexus::config::secrets::previous_keys:
#       convert_to: Sensitive
#   nexus::config::secrets::key_id: 'key-2027'
#   nexus::config::secrets::key: ENC[PKCS7,...]
#   nexus::config::secrets::previous_keys:
#     key-2026: ENC[PKCS7,...]
#
class nexus::config::secrets (
  Variant[String[1], Sensitive[String[1]]] $key,
  Pattern[/\A[A-Za-z0-9._-]+\z/] $key_id = 'puppet',
  Variant[Hash[String[1], Variant[String[1], Sensitive[String[1]]]], Sensitive[Hash[String[1], String[1]]]] $previous_keys = {},
  Optional[Stdlib::Absolutepath] $key_file = undef,
) {
  unless defined(Class['nexus']) {
    fail('nexus::config::secrets: declare the class nexus first, whose work_dir, user and group it uses')
  }
  unless defined(Class['nexus::config::device']) {
    fail('nexus::config::secrets: the rest api device is needed (nexus::manage_config and nexus::manage_api_resources)')
  }

  $all_keys = { $key_id => unwrap($key) } + unwrap($previous_keys).map |$id, $value| { [$id, unwrap($value)] }.convert_to(Hash)
  $all_keys.each |$id, $value| {
    unless $id =~ /\A[A-Za-z0-9._-]+\z/ and $value =~ /\A[A-Za-z0-9+\/=_-]+\z/ {
      fail("nexus::config::secrets: the key ${id} must be written with letters, digits and + / = _ - only")
    }
  }
  if $key_id in unwrap($previous_keys) {
    fail("nexus::config::secrets: ${key_id} is the current key, not a previous one")
  }
  $real_key_file = pick($key_file, "${nexus::work_dir}/etc/secrets.json")

  $key_list = $all_keys.map |$id, $value| {
    $entry = { 'id' => $id, 'key' => $value }
    $entry
  }
  $content = nexus::to_json({ 'active' => $key_id, 'keys' => $key_list })

  file { $real_key_file:
    ensure    => file,
    owner     => $nexus::user,
    group     => $nexus::group,
    mode      => '0600',
    content   => Sensitive($content),
    show_diff => false,
    backup    => false,
    require   => Class['nexus::package'],
    notify    => Class['nexus::service'],
  }

  file_line { 'nexus-secrets-file':
    path    => "${nexus::work_dir}/etc/nexus.properties",
    match   => '^nexus.secrets.file=',
    line    => "nexus.secrets.file=${real_key_file}",
    require => File[$real_key_file],
    notify  => Class['nexus::service'],
  }

  nexus_secrets_key { $key_id:
    key_digest => Sensitive(nexus::digest($key)),
    require    => Class['nexus::service'],
  }
}
