# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_eula',
  docs: <<~EOS,
    @summary Accept the end user license agreement of the community edition of nexus repository manager.

    The community edition answers every download and upload with 403 until its end user license
    agreement (https://links.sonatype.com/products/nxrm/ce-eula) is accepted, in the web interface
    or through the rest api. accepted => true accepts it on your behalf: set it only if you agree
    to that agreement. A Nexus without the agreement to accept (the pro edition, or a version
    older than the agreement) has nothing to change.

    Please use the class nexus::config::eula instead of this type directly.

    @example Accept the end user license agreement
      nexus_eula { 'community':
        accepted => true,
      }
  EOS
  features: ['custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'The agreement cannot be removed: absent changes nothing.',
      default: 'present'
    },
    name: {
      type: 'String[1]',
      desc: 'A name for the agreement, like community: there is one.',
      behaviour: :namevar
    },
    accepted: {
      type: 'Boolean',
      desc: 'Whether the agreement is accepted: true only, as Puppet does not decline it (false fails the resource).'
    }
  },
)
