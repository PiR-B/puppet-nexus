# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_cleanup_policy',
  docs: <<~EOS,
    @summary Manage a cleanup policy of nexus repository manager.

    A cleanup policy selects the components to delete in the repositories it is applied to
    (see the cleanup_policy_names parameter of the repository defined types). Every criterion
    set must match for a component to be deleted; a criterion left out is removed from the policy.
    Which criteria a format supports depends on the Nexus version: Nexus refuses the others.

    The space is freed by the "Admin - Compact blob store" task (see nexus_task).

    Deleting a cleanup policy a repository still names is refused, or drops the policy from that
    repository, depending on the Nexus version: a policy being removed is removed after the
    nexus_repository resources of the catalog.

    @example Delete proxied content stored 30 days ago or more and not downloaded for 60 days
      nexus_cleanup_policy { 'proxy-unused':
        format            => '*',
        last_blob_updated => 30,
        last_downloaded   => 60,
      }
  EOS
  features: ['custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this cleanup policy should be present or absent.',
      default: 'present'
    },
    name: {
      type: 'String[1]',
      desc: 'The name of the cleanup policy. Nexus refuses a second policy whose name differs only in case: write it as Nexus has it.',
      behaviour: :namevar
    },
    format: {
      type: 'String[1]',
      desc: 'The repository format this policy applies to, like docker or npm; * for all formats.'
    },
    notes: {
      type: 'Optional[String[1]]',
      desc: 'A description of the policy.'
    },
    last_blob_updated: {
      type: 'Optional[Integer[1]]',
      desc: 'Component age: components published more than this number of days ago.'
    },
    last_downloaded: {
      type: 'Optional[Integer[1]]',
      desc: 'Component usage: components not downloaded during this number of days.'
    },
    release_type: {
      type: "Optional[Enum['RELEASES', 'PRERELEASES']]",
      desc: 'Only release or only pre-release components (formats that tell them apart).'
    },
    asset_regex: {
      type: 'Optional[String[1]]',
      desc: 'Components with at least one asset whose name matches this regular expression.'
    },
    retain: {
      type: 'Optional[Integer[1]]',
      desc: 'Keep this number of the most recent versions of each component (formats that support it).'
    },
    sort_by: {
      type: 'Optional[Enum[version, date]]',
      desc: 'How the versions kept by retain are ordered.'
    }
  },
)

# A cleanup policy in use is refused or dropped from its repositories when it is deleted: remove it
# after the repositories of the catalog, but a present one that still names it (requiring it would
# make a cycle with the autorequire of nexus_repository).
Puppet::Type.type(:nexus_cleanup_policy).autorequire(:nexus_repository) do
  next [] unless self[:ensure].to_s == 'absent'

  catalog.resources.select do |resource|
    next false unless resource.type == :nexus_repository

    cleanup = resource[:attributes].is_a?(Hash) ? resource[:attributes]['cleanup'] : nil
    names = cleanup.is_a?(Hash) ? [cleanup['policyNames']].flatten.compact : []
    resource[:ensure].to_s == 'absent' || !names.include?(self[:name])
  end
end
