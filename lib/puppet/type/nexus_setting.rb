# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_setting',
  docs: <<~EOS,
        @summary Raw provider to set settings over the nexus repository manager rest api.

        Please use nexus::config::* classes instead of this one directly.
  EOS
  features: ['custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this resource should be present or absent on the target system.',
      default: 'present'
    },
    name: {
      type: 'String',
      desc: 'The api endpoint of simple nexus config settings.',
      behaviour: :namevar
    },
    attributes: {
      type: 'Variant[Hash, Array]',
      desc: 'The config settings returned from the given api endpoint (a list for some, like the active realms).'
    },
    secrets: {
      type: 'Optional[Sensitive[Hash[String[1], Data]]]',
      desc: 'Settings Nexus does not return, like a password: merged into the attributes (nested hashes too) on every change, sent again when they differ from the ones last sent, never shown.',
      sensitive: true
    },
    unordered: {
      type: 'Array[String[1]]',
      desc: 'The attributes whose list Nexus returns in an order of its own: compared in any order.',
      behaviour: :parameter,
      default: []
    }
  },
)
