# frozen_string_literal: true

require 'puppet/resource_api'
require_relative '../../puppet_x/nexus/sensitive'

Puppet::ResourceApi.register_type(
  name: 'nexus_ldap_server',
  docs: <<~EOS,
    @summary Manage an LDAP server connection of nexus repository manager.

    Users of the directory can then log in once LdapRealm is active (see nexus::config::realms);
    with ldap_groups_as_roles, the members of an LDAP group get the nexus_role whose id is the group name.
    A connection over ldaps with use_trust_store needs the server's certificate authority in the
    Nexus truststore (see nexus_truststore_certificate): such a server is applied after the
    nexus_truststore_certificate resources of the catalog.

    The bind password is sent with every change, and again when it differs from the one last sent:
    Nexus does not return it.

    @example Users and their groups (memberOf), bound with a service account over ldaps
      nexus_ldap_server { 'directory':
        protocol                 => 'ldaps',
        use_trust_store          => true,
        host                     => 'ldap.example.com',
        port                     => 636,
        search_base              => 'dc=example,dc=com',
        auth_scheme              => 'SIMPLE',
        auth_username            => 'uid=nexus,ou=people,dc=example,dc=com',
        auth_password            => Sensitive('secret'),
        user_base_dn             => 'ou=people',
        user_object_class        => 'person',
        ldap_groups_as_roles     => true,
        group_type               => 'dynamic',
        user_member_of_attribute => 'memberOf',
      }
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this LDAP server should be present or absent.',
      default: 'present'
    },
    name: {
      type: 'String[1]',
      desc: 'The name of the LDAP server connection.',
      behaviour: :namevar
    },
    protocol: {
      type: 'Enum[ldap, ldaps]',
      desc: 'The protocol of the connection.',
      default: 'ldaps'
    },
    use_trust_store: {
      type: 'Boolean',
      desc: 'Check the server certificate against the Nexus truststore rather than the Java default one.',
      default: false
    },
    host: {
      type: 'String[1]',
      desc: 'The host name of the LDAP server.'
    },
    port: {
      type: 'Integer[1, 65535]',
      desc: 'The port of the LDAP server.'
    },
    search_base: {
      type: 'String[1]',
      desc: 'The base DN of the directory, like dc=example,dc=com.'
    },
    auth_scheme: {
      type: "Enum['NONE', 'SIMPLE', 'DIGEST_MD5', 'CRAM_MD5']",
      desc: 'How Nexus binds to the server: NONE for an anonymous bind.',
      default: 'NONE'
    },
    auth_realm: {
      type: 'Optional[String[1]]',
      desc: 'The SASL realm (DIGEST_MD5 and CRAM_MD5).'
    },
    auth_username: {
      type: 'Optional[String[1]]',
      desc: 'The DN or user name Nexus binds with.'
    },
    auth_password: {
      type: 'Optional[Variant[String[1], Sensitive[String[1]]]]',
      desc: 'The bind password, required by Nexus for every scheme but NONE. Nexus does not return it: it is sent again when it differs from the one last sent.',
      sensitive: true
    },
    connection_timeout_seconds: {
      type: 'Integer[1, 3600]',
      desc: 'How long to wait for the server.',
      default: 30
    },
    connection_retry_delay_seconds: {
      type: 'Integer[0]',
      desc: 'How long to wait before retrying after a failure.',
      default: 300
    },
    max_incidents_count: {
      type: 'Integer[0]',
      desc: 'How many failed connections in a row are tolerated.',
      default: 3
    },
    user_base_dn: {
      type: 'Optional[String[1]]',
      desc: 'Where the users are, relative to search_base, like ou=people.'
    },
    user_subtree: {
      type: 'Boolean',
      desc: 'Look for users in the subtrees of user_base_dn too.',
      default: false
    },
    user_object_class: {
      type: 'String[1]',
      desc: 'The object class of the users.',
      default: 'inetOrgPerson'
    },
    user_ldap_filter: {
      type: 'Optional[String[1]]',
      desc: 'An LDAP filter users must also match, like (memberOf=cn=nexus,ou=groups,dc=example,dc=com).'
    },
    user_id_attribute: {
      type: 'String[1]',
      desc: 'The attribute holding the user id (the login).',
      default: 'uid'
    },
    user_real_name_attribute: {
      type: 'String[1]',
      desc: 'The attribute holding the full name.',
      default: 'cn'
    },
    user_email_address_attribute: {
      type: 'String[1]',
      desc: 'The attribute holding the email address.',
      default: 'mail'
    },
    user_password_attribute: {
      type: 'Optional[String[1]]',
      desc: 'The attribute holding the password; when unset, Nexus checks passwords with a bind as the user.'
    },
    ldap_groups_as_roles: {
      type: 'Boolean',
      desc: 'Map the LDAP groups of a user to Nexus roles.',
      default: false
    },
    group_type: {
      type: 'Optional[Enum[static, dynamic]]',
      desc: 'static: groups list their members; dynamic: users list their groups (user_member_of_attribute).'
    },
    group_base_dn: {
      type: 'Optional[String[1]]',
      desc: 'Where the groups are, relative to search_base (static groups).'
    },
    group_subtree: {
      type: 'Boolean',
      desc: 'Look for groups in the subtrees of group_base_dn too (static groups).',
      default: false
    },
    group_object_class: {
      type: 'Optional[String[1]]',
      desc: 'The object class of the groups (static groups).'
    },
    group_id_attribute: {
      type: 'Optional[String[1]]',
      desc: 'The attribute holding the group id (static groups).'
    },
    group_member_attribute: {
      type: 'Optional[String[1]]',
      desc: 'The attribute of a group listing its members (static groups).'
    },
    group_member_format: {
      type: 'Optional[String[1]]',
      desc: 'How a member is written in group_member_attribute, like ${dn} or ${username} (static groups).'
    },
    user_member_of_attribute: {
      type: 'Optional[String[1]]',
      desc: 'The attribute of a user listing its groups, like memberOf (dynamic groups).'
    }
  },
)

# The bind password is never shown, also when the manifest does not give it as Sensitive
PuppetX::Nexus::Sensitive.always(Puppet::Type.type(:nexus_ldap_server), :auth_password)

# With use_trust_store, Nexus checks the certificate of the server against its truststore, and refuses
# a server it cannot connect to: a present LDAP server is applied after the certificates the catalog
# adds to the truststore (a certificate being removed is not waited for)
Puppet::Type.type(:nexus_ldap_server).autorequire(:nexus_truststore_certificate) do
  next [] if self[:ensure].to_s == 'absent' || self[:use_trust_store].to_s != 'true'

  catalog.resources.select { |resource| resource.type == :nexus_truststore_certificate && resource[:ensure].to_s != 'absent' }.map(&:title)
end
