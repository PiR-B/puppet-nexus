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
