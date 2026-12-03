# frozen_string_literal: true

require 'puppet/resource_api'
require_relative '../../puppet_x/nexus/sensitive'

Puppet::ResourceApi.register_type(
  name: 'nexus_repository_webhook',
  docs: <<~EOS,
    @summary Manage a webhook of a repository of nexus repository manager.

    Nexus sends an HTTP POST with a JSON body to the url on the events of the repository: component
    (a component created, updated or deleted, like an image pushed to a docker repository) and asset
    (a file of a component). With a secret, the body is signed with HMAC-SHA1 in the
    X-Nexus-Webhook-Signature header.

    Nexus gives a webhook no name: the title is kept in its notes, which find it again. A webhook
    without notes, made in the web interface, is left alone. Newer Nexus versions refuse a url on a
    private address unless it is allowed in nexus::config::ssrf_protection. A webhook is applied
    after the nexus_repository it names.

    The secret is sent with every change, and again when it differs from the one last sent, never
    shown: Nexus returns it masked, and keeps the one it has when the manifest gives none.

    @example Know when an image is pushed to a docker repository
      nexus_repository_webhook { 'docker-hosted images':
        repository => 'docker-hosted',
        events     => ['component'],
        url        => 'https://hooks.example.com/nexus',
        secret     => Sensitive('hmac-key'),
      }
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this webhook should be present or absent.',
      default: 'present'
    },
    name: {
      type: 'String[1]',
      desc: 'The name of the webhook, kept in its notes.',
      behaviour: :namevar
    },
    repository: {
      type: 'String[1]',
      desc: 'The name of the repository whose events are sent.'
    },
    events: {
      type: "Array[Enum['component', 'asset'], 1]",
      desc: 'The events sent, in any order: component, asset.'
    },
    url: {
      type: 'Pattern[/\A[hH][tT][tT][pP][sS]?:\/\/\S+\z/]',
      desc: 'Where Nexus sends the POST requests.'
    },
    secret: {
      type: 'Optional[Variant[String[1], Sensitive[String[1]]]]',
      desc: 'The key of the HMAC signature of the body. Sent again when it differs from the one last sent, never shown.'
    },
    enabled: {
      type: 'Boolean',
      desc: 'Whether the webhook is enabled.',
      default: true
    }
  },
)

# Nexus refuses a webhook naming a repository that does not exist yet
Puppet::Type.type(:nexus_repository_webhook).autorequire(:nexus_repository) do
  (self[:ensure].to_s == 'absent') ? [] : [self[:repository]].compact
end

# The secret is never shown, also when the manifest does not give it as Sensitive
PuppetX::Nexus::Sensitive.always(Puppet::Type.type(:nexus_repository_webhook), :secret)
