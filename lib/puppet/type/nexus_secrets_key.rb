# frozen_string_literal: true

require 'puppet/resource_api'
require_relative '../../puppet_x/nexus/sensitive'

Puppet::ResourceApi.register_type(
  name: 'nexus_secrets_key',
  docs: <<~EOS,
    @summary Have nexus repository manager encrypt its stored secrets again with a key.

    Nexus encrypts the secrets it stores with the key the nexus.secrets.file property names (see the
    class nexus::config::secrets, which manages the key file and this resource). The secrets stored
    before stay encrypted with the key they were stored with, until Nexus is asked to encrypt them
    again. Nexus does not say which key its secrets use: the key this resource re-encrypted with is
    recorded in Puppet's state directory (vardir) on the agent, and the re-encryption is asked once
    per key (again only if that record is lost, which does no harm).

    Nexus must know the key (it reads the key file when it starts): while it does not, the resource
    asks again for up to timeout seconds. As a change of the key file restarts Nexus, also when the
    id stays, the resource first waits (up to 300 seconds, reading only) for Nexus to answer.

    The record holds a digest of the key too. Another value under the same id makes the secrets
    stored with the first one unreadable: the resource then fails, but only once Nexus has the new
    key file, so this is reported, not prevented. Never change the value of a key id; give a new key
    a new id (see nexus::config::secrets).

    @example Encrypt the secrets with the key key-2026
      nexus_secrets_key { 'key-2026': }
  EOS
  features: ['custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'present: the secrets are encrypted again with the key. absent forgets the record only.',
      default: 'present'
    },
    name: {
      type: 'Pattern[/\A[A-Za-z0-9._-]+\z/]',
      desc: 'The id of the key, as in the key file.',
      behaviour: :namevar
    },
    key_digest: {
      type: 'Optional[Variant[String[1], Sensitive[String[1]]]]',
      desc: 'The SHA-256 digest of the key (see the function nexus::digest), as Sensitive. Never shown; the record is readable by its owner only.'
    },
    timeout: {
      type: 'Integer[0, 3600]',
      desc: 'How long to keep asking while Nexus does not know the key yet, in seconds.',
      behaviour: :parameter,
      default: 300
    }
  },
)

# The digest is never shown
PuppetX::Nexus::Sensitive.always(Puppet::Type.type(:nexus_secrets_key), :key_digest)
