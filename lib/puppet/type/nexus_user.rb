# frozen_string_literal: true

require 'puppet/resource_api'
require_relative '../../puppet_x/nexus/sensitive'

Puppet::ResourceApi.register_type(
  name: 'nexus_user',
  docs: <<~EOS,
        @summary Manage nexus repository users
        ```puppet
        nexus_user { 'user.name':
          ensure        => 'present',
          user_id       => 'user.name',
          password      => 'hunter2',
          first_name    => 'Foo',
          last_name     => 'Bar',
          email_address => 'foo.bar@example.org',
          status        => 'active',
          roles         => ['nx-admin'],
        }
        ```

        The password, the names and the email address are needed to create a user only. On an existing
        user, the names, the email address, the status, the roles and the password a manifest leaves out
        keep what Nexus has. A user is removed by its name alone.

        Only the local users (source default) are read, but a user the catalog names that is not a local
        one is looked up by its id in every source, so that the roles of a user of an external source (like
        LDAP) can be managed with `source => 'LDAP'`. `puppet resource nexus_user` lists the local users.

        ```puppet
        # the built-in anonymous user (nobody logs in as it): its roles only
        nexus_user { 'anonymous':
          roles => ['anonymous-public-read'],
        }

        nexus_user { 'old.user':
          ensure => absent,
        }
        ```
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  # Nexus refuses a user with a role that does not exist
  autorequire: {
    nexus_role: '$roles'
  },
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this resource should be present or absent on the target system.',
      default: 'present'
    },
    user_id: {
      type: 'String',
      desc: 'The login name of the user.',
      behaviour: :namevar
    },
    password: {
      type: 'Optional[Variant[String[1], Sensitive[String[1]]]]',
      desc: 'The password of the user. Optional: needed only to create a user; an existing user keeps its own. Nexus does not return it: compared by logging in, for an active user only.',
      sensitive: true
    },
    first_name: {
      type: 'Optional[String]',
      desc: 'The first name of the user. Optional: needed only to create a user (the provider refuses to create one without it); left out, an existing user keeps the one Nexus has.'
    },
    last_name: {
      type: 'Optional[String]',
      desc: 'The last name of the user. Optional: needed only to create a user (the provider refuses to create one without it); left out, an existing user keeps the one Nexus has.'
    },
    email_address: {
      type: 'Optional[String]',
      desc: 'The email address of the user. Optional: needed only to create a user (the provider refuses to create one without it); left out, an existing user keeps the one Nexus has.'
    },
    source: {
      type: 'String',
      desc: 'The datasource of the user. e.g. local or ldap source name.',
      default: 'default'
    },
    status: {
      type: 'Optional[Enum[active,disabled,changepassword]]',
      desc: 'The user status. A new user left without one is active; an existing one keeps the status it has.'
    },
    read_only: {
      type: 'Boolean',
      desc: 'The status of the user if it is read only.',
      behaviour: :read_only
    },
    roles: {
      type: 'Optional[Array[String]]',
      desc: 'The roles assigned to the user. A new user left without them gets nx-anonymous; an existing one keeps the roles it has.'
    },
    external_roles: {
      type: 'Optional[Array[String]]',
      desc: 'The roles an external source (like LDAP) gives the user, as Nexus reads them. Refused on a local user (source default): Nexus would add them to its roles.'
    }
  },
)

# The password is never shown, also when the manifest does not give it as Sensitive
PuppetX::Nexus::Sensitive.always(Puppet::Type.type(:nexus_user), :password)
