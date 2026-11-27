# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_truststore_certificate',
  docs: <<~EOS,
    @summary Manage a certificate of the nexus repository manager truststore.

    Nexus uses its truststore for the connections that enable use_trust_store, like an LDAP
    server over ldaps or a proxy repository whose remote uses a private certificate authority.

    The title is the subject common name of the certificate: Nexus identifies its certificates
    by fingerprint and the common name is how a certificate is found again. The certificate is
    compared by fingerprint, so a renewed certificate of the same name replaces the old one: the
    new one is added first, then the others of that name are removed. Two certificates of the same
    name cannot both be kept (an old and a new root during a rotation, for example): the truststore
    keeps the one the manifest gives and removes the others, and ensure => absent removes all of them.

    @example Trust a private root certificate authority
      nexus_truststore_certificate { 'Example Root CA':
        pem => file('profile/example-root-ca.pem'),
      }
  EOS
  features: ['custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this certificate should be in the truststore.',
      default: 'present'
    },
    name: {
      type: 'String[1]',
      desc: 'The subject common name of the certificate.',
      behaviour: :namevar
    },
    pem: {
      type: 'String[1]',
      desc: 'The certificate, PEM encoded.'
    },
    fingerprints: {
      type: 'Array[String]',
      desc: 'The SHA-1 fingerprints of the certificates of this name in the truststore.',
      behaviour: :read_only
    }
  },
)
