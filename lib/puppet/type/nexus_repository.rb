# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_repository',
  docs: <<~EOS,
        @summary Raw provider to configure repository over the nexus repository manager rest api.

        Please use the defined types instead of this one directly.

        Only the attributes set in the manifest are compared with the repository's configuration:
        fields the rest api returns without being set (newer Nexus versions add some) do not
        report a change.

        Nexus refuses a repository naming a blobstore, a routing rule, a cleanup policy or a group
        member that does not exist: a repository is applied after the nexus_blobstore, the
        nexus_routing_rule, the nexus_cleanup_policy and the member nexus_repository resources it names.

        The secrets are merged into the attributes (nested hashes too) on every change, and never shown.
        Nexus does not return them: they are sent again when they differ from the ones last sent. The
        signing block of an alpine, an apt or a terraform repository (`alpineSigning`, `aptSigning` or
        `terraformSigning`) is also compared with the private key Nexus returns (secrets without a keypair
        remove the one Nexus holds). Give that block in secrets: in the attributes, it is not compared.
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
      desc: 'The name of the resource you want to manage.',
      behaviour: :namevar
    },
    format: {
      type: 'String',
      desc: 'The format of the resource you want to manage',
      behaviour: :init_only
    },
    type: {
      type: 'Enum[group, hosted, proxy]',
      desc: 'Repository type.',
      behaviour: :init_only
    },
    attributes: {
      type: 'Hash',
      desc: 'The config settings of this repository definition.'
    },
    secrets: {
      type: 'Optional[Sensitive[Hash[String[1], Data]]]',
      desc: 'Settings Nexus does not return, like the password of the remote: merged into the attributes on every change, sent again when they differ from the ones last sent, never shown.',
      sensitive: true
    }
  },
)

# Nexus refuses a repository naming a blobstore, a routing rule, a cleanup policy or a member that does not exist yet
Puppet::Type.type(:nexus_repository).instance_eval do
  {
    nexus_blobstore: ['storage', 'blobStoreName'],
    nexus_routing_rule: ['routingRuleName'],
    nexus_cleanup_policy: ['cleanup', 'policyNames'],
    nexus_repository: ['group', 'memberNames'],
  }.each do |type, path|
    autorequire(type) do
      next [] if self[:ensure].to_s == 'absent'

      [path.reduce(self[:attributes]) { |value, key| value.is_a?(Hash) ? value[key] : nil }].flatten.compact
    end
  end
end
