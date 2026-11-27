# frozen_string_literal: true

require 'openssl'
require 'puppet/resource_api/simple_provider'
require_relative '../../../puppet_x/nexus/device'

# Implementation for the nexus_truststore_certificate type using the Resource API.
class Puppet::Provider::NexusTruststoreCertificate::NexusTruststoreCertificate < Puppet::ResourceApi::SimpleProvider
  # Puppet loads a provider file more than once: each constant is assigned once
  ENDPOINT = 'security/ssl/truststore' unless const_defined?(:ENDPOINT, false)

  # The connection to the rest api is set up at the first read or change
  prepend PuppetX::Nexus::Device

  # Return the requested certificates as resources, one per subject common name with the
  # fingerprints of every certificate of that name
  def get(context, names = nil)
    certificates(context).reject { |c| c['subjectCommonName'].nil? }.group_by { |c| c['subjectCommonName'] }.map { |name, list|
      next unless names.nil? || names.empty? || names.include?(name)

      { name: name, ensure: 'present', pem: list.first['pem'], fingerprints: list.map { |c| c['fingerprint'] }.sort }
    }.compact
  end

  # In sync when the certificate of the manifest is the only one of its name: compared by
  # fingerprint, whatever the line breaks
  def insync?(_context, _name, property_name, is_hash, should_hash)
    return nil unless property_name == :pem

    is_hash[:fingerprints] == [fingerprint(should_hash[:pem])]
  end

  def create(context, name, should)
    check_title(name, should)

    res = context.transport.post_request_text(context, ENDPOINT, should[:pem])

    raise Puppet::ResourceError, res.body unless res.success?
  end

  # A certificate cannot be changed in place: the new one is added first (unless it is there
  # already), then the others of the same name are removed, so a refused certificate never removes
  # the one in use.
  def update(context, name, should)
    check_title(name, should)

    wanted = fingerprint(should[:pem])
    current = certificates(context).select { |c| c['subjectCommonName'] == name }
    create(context, name, should) unless current.any? { |c| c['fingerprint'] == wanted }
    current.reject { |c| c['fingerprint'] == wanted }.each { |certificate| remove(context, certificate) }
  end

  def delete(context, name)
    certificates(context).select { |c| c['subjectCommonName'] == name }.each { |certificate| remove(context, certificate) }
  end

  private

  def remove(context, certificate)
    res = context.transport.delete_request(context, "#{ENDPOINT}/#{certificate['id']}")
    raise Puppet::ResourceError, res.body unless res.success?
  end

  def check_title(name, should)
    common_name = subject_common_name(should[:pem])
    return if common_name == name

    raise Puppet::ResourceError, "the certificate's subject common name is #{common_name.inspect}: use it as the title"
  end

  def certificates(context)
    res = context.transport.get_request(context, ENDPOINT)

    raise Puppet::ResourceError, res.body unless res.success?

    Puppet::Util::Json.load(res.body)
  end

  # SHA-1 fingerprint written as the rest api writes it: upper case, colon separated
  def fingerprint(pem)
    OpenSSL::Digest::SHA1.hexdigest(OpenSSL::X509::Certificate.new(pem).to_der).upcase.scan(%r{..}).join(':')
  end

  def subject_common_name(pem)
    entry = OpenSSL::X509::Certificate.new(pem).subject.to_a.find { |key, _value, _type| key == 'CN' }
    entry && entry[1]
  end
end
