# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_routing_rule',
  docs: <<~EOS,
    @summary Manage a routing rule of nexus repository manager.

    A routing rule decides which requests a proxy repository passes to its remote: with mode allow,
    only the paths a matcher matches; with mode block, every path but those. A proxy repository
    names its rule in the routing_rule parameter of its defined type.

    Nexus refuses a repository naming a rule that does not exist, and the deletion of a rule a
    repository still uses: a repository is applied after the rule it names, and a rule being
    removed is removed after the nexus_repository resources of the catalog.

    @example Fetch the release files of two projects only
      nexus_routing_rule { 'github-releases':
        description => 'The projects whose release files are proxied',
        mode        => 'allow',
        matchers    => ['^/prometheus/node_exporter/releases/download/.*', '^/grafana/loki/releases/download/.*'],
      }
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this routing rule should be present or absent.',
      default: 'present'
    },
    name: {
      type: 'Pattern[/\A[a-zA-Z0-9\-][a-zA-Z0-9_\-.]*\z/]',
      desc: 'The name of the routing rule.',
      behaviour: :namevar
    },
    description: {
      type: 'Optional[String[1]]',
      desc: 'A description of the routing rule.'
    },
    mode: {
      type: 'Enum[allow, block]',
      desc: 'allow: only the requests whose path a matcher matches go to the remote; block: those do not.'
    },
    matchers: {
      type: 'Array[String[1], 1]',
      desc: 'Regular expressions on the path of a request, like ^/project/.*. Nexus refuses an invalid one.'
    }
  },
)

# Nexus refuses to delete a routing rule in use: remove it after the repositories of the catalog,
# but a present one that still names it (Nexus would refuse that anyway; requiring it would make a cycle).
Puppet::Type.type(:nexus_routing_rule).autorequire(:nexus_repository) do
  next [] unless self[:ensure].to_s == 'absent'

  catalog.resources.select do |resource|
    next false unless resource.type == :nexus_repository

    attributes = resource[:attributes]
    resource[:ensure].to_s == 'absent' || !(attributes.is_a?(Hash) && attributes['routingRuleName'] == self[:name])
  end
end
