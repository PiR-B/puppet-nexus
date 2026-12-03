# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_blobstore',
  docs: <<~EOS,
        @summary Raw provider to configure blobstore over the nexus repository manager rest api.

        Please use the defined types instead of this one directly.

        Nexus refuses to delete a blobstore a repository uses: a blobstore being removed is removed
        after the nexus_repository resources of the catalog.
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this resource should be present or absent on the target system.',
      default: 'present'
    },
    name: {
      type: 'String',
      desc: 'The name of the resource you want to manage.',
      behaviour: :namevar
    },
    type: {
      type: 'Enum[azure, file, s3]',
      desc: 'Blobstore type.',
      behaviour: :init_only
    },
    secrets: {
      type: 'Optional[Sensitive[Hash[String[1], Data]]]',
      desc: 'Settings Nexus does not return, like the secret access key of an S3 bucket: merged into the attributes on every change, sent again when they differ from the ones last sent.',
      sensitive: true
    },
    attributes: {
      type: 'Hash',
      desc: 'The config settings of this blobstore definition.'
    }
  },
)

# Nexus refuses to delete a blobstore in use: remove it after the repositories of the catalog, but a
# present one that still names it (Nexus would refuse that anyway; requiring it would make a cycle).
Puppet::Type.type(:nexus_blobstore).autorequire(:nexus_repository) do
  next [] unless self[:ensure].to_s == 'absent'

  catalog.resources.select do |resource|
    next false unless resource.type == :nexus_repository

    storage = resource[:attributes].is_a?(Hash) ? resource[:attributes]['storage'] : nil
    resource[:ensure].to_s == 'absent' || !(storage.is_a?(Hash) && storage['blobStoreName'] == self[:name])
  end
end
