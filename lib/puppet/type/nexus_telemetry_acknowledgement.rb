# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_telemetry_acknowledgement',
  docs: <<~EOS,
    @summary Acknowledge that the telemetry of nexus repository manager is mandatory.

    Newer Nexus versions send telemetry that cannot be turned off, and report a "Baseline
    Telemetry" status check as unhealthy until an administrator acknowledges it, in the web
    interface or through the rest api. acknowledged => true records that acknowledgement on your
    behalf. A Nexus without it (an older version) has nothing to change.

    Please use the class nexus::config::telemetry instead of this type directly.

    @example Acknowledge the mandatory telemetry
      nexus_telemetry_acknowledgement { 'mandatory':
        acknowledged => true,
      }
  EOS
  features: ['custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'The acknowledgement cannot be removed: absent changes nothing.',
      default: 'present'
    },
    name: {
      type: 'String[1]',
      desc: 'A name for the acknowledgement, like mandatory: there is one.',
      behaviour: :namevar
    },
    acknowledged: {
      type: 'Boolean',
      desc: 'Whether the mandatory telemetry is acknowledged: true only, as Puppet does not take it back (false fails the resource).'
    }
  },
)
