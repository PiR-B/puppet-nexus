# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_capability',
  docs: <<~EOS,
    @summary Manage a capability of nexus repository manager, like the base url.

    A capability is a piece of configuration identified by its type, like baseurl (the url Nexus
    uses for the links it makes). The title is the type: this resource is for the types that have
    one capability (Nexus refuses a second base url). GET /service/rest/v1/capabilities/types lists
    the types and their properties. The webhooks of a repository, of which there may be many, are
    managed by nexus_repository_webhook and are left out here.

    The properties are the whole set: one left out of the manifest is removed. A password property
    (like the secret of the global webhook, webhook.global) goes in secrets: Nexus returns it masked, so it is never shown, and
    it is sent again when it differs from the one last sent; one Nexus holds but neither the
    properties nor the secrets give is kept. Nexus adds the
    capabilities it needs itself (node identity, scheduler...): leave those alone.

    @example The url of Nexus behind a reverse proxy
      nexus_capability { 'baseurl':
        properties => { 'url' => 'https://nexus.example.com' },
      }
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this capability should be present or absent.',
      default: 'present'
    },
    name: {
      type: 'String[1]',
      desc: 'The type of the capability, like baseurl.',
      behaviour: :namevar
    },
    enabled: {
      type: 'Boolean',
      desc: 'Whether the capability is enabled.',
      default: true
    },
    notes: {
      type: 'Optional[String[1]]',
      desc: 'Notes about the capability.'
    },
    properties: {
      type: 'Hash[String[1], Scalar]',
      desc: 'The properties of the capability. Nexus keeps every value as a string.',
      default: {}
    },
    secrets: {
      type: 'Optional[Sensitive[Hash[String[1], Scalar]]]',
      desc: 'The password properties, which Nexus returns masked: sent with the properties on every change and again when they differ from the ones last sent, never shown.',
      sensitive: true
    }
  },
)
