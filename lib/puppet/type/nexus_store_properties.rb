# frozen_string_literal: true

require 'puppet/resource_api'
require_relative '../../puppet_x/nexus/sensitive'

Puppet::ResourceApi.register_type(
  name: 'nexus_store_properties',
  docs: <<~EOS,
    @summary The connection of nexus repository manager to the database of its data store.

    Nexus reads it from `<work_dir>/etc/fabric/nexus-store.properties` and, at every start, writes the
    file back in a form of its own (a time stamp, its key order, its escaping). The file is therefore
    compared by its values: the properties and the password given are set, the other properties Nexus
    wrote are kept. The password is compared with the one in the file, and never shown. The file is
    written in place, its owner and mode kept (a new file is readable by its owner only).

    Use the postgresql_* parameters of the class nexus rather than this type directly.

    @example The PostgreSQL database of Nexus
      nexus_store_properties { '/opt/sonatype/sonatype-work/nexus3/etc/fabric/nexus-store.properties':
        properties => {
          'name'     => 'nexus',
          'type'     => 'jdbc',
          'jdbcUrl'  => 'jdbc:postgresql://db.example.com:5432/nexus',
          'username' => 'nexus',
        },
        password   => Sensitive('secret'),
      }
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether the file should be present or absent.',
      default: 'present'
    },
    name: {
      type: 'Pattern[/\A\//]',
      desc: 'The absolute path of the properties file.',
      behaviour: :namevar
    },
    properties: {
      type: 'Hash[String[1], String]',
      desc: 'The properties to set, plain or escaped as in the file (jdbc\:postgresql\://...). The other properties of the file are kept.',
      default: {}
    },
    password: {
      type: 'Optional[Variant[String[1], Sensitive[String[1]]]]',
      desc: 'The password property. Compared with the one in the file, never shown.',
      sensitive: true
    }
  },
)

# The password is never shown, also when the manifest does not give it as Sensitive
PuppetX::Nexus::Sensitive.always(Puppet::Type.type(:nexus_store_properties), :password)
