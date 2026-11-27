# frozen_string_literal: true

require 'spec_helper'
require 'openssl'

ensure_module_defined('Puppet::Provider::NexusTruststoreCertificate')
require 'puppet/provider/nexus_truststore_certificate/nexus_truststore_certificate'

RSpec.describe Puppet::Provider::NexusTruststoreCertificate::NexusTruststoreCertificate do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  # A throwaway self-signed certificate
  def certificate(common_name)
    key = OpenSSL::PKey::RSA.new(2048)
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.serial = rand(1..1_000_000)
    cert.subject = cert.issuer = OpenSSL::X509::Name.parse("/CN=#{common_name}")
    cert.public_key = key.public_key
    cert.not_before = Time.now
    cert.not_after = Time.now + 3600
    cert.sign(key, OpenSSL::Digest.new('SHA256'))
    cert
  end

  let(:cert) { certificate('Example Root CA') }
  let(:fingerprint) { OpenSSL::Digest::SHA1.hexdigest(cert.to_der).upcase.scan(%r{..}).join(':') }

  before(:each) do
    allow(transport).to receive(:get_request).with(context, 'security/ssl/truststore')
                                             .and_return(response([{ 'id' => fingerprint, 'fingerprint' => fingerprint, 'pem' => cert.to_pem,
                                                                     'subjectCommonName' => 'Example Root CA' }]))
  end

  it 'finds a certificate by subject common name' do
    expect(provider.get(context, ['Example Root CA'])).to eq([{ name: 'Example Root CA', ensure: 'present', pem: cert.to_pem, fingerprints: [fingerprint] }])
  end

  it 'compares by fingerprint, whatever the line breaks' do
    is = { pem: cert.to_pem, fingerprints: [fingerprint] }
    expect(provider.insync?(context, 'Example Root CA', :pem, is, { pem: cert.to_pem.gsub("\n", "\r\n") })).to be(true)
    expect(provider.insync?(context, 'Example Root CA', :pem, is, { pem: certificate('Example Root CA').to_pem })).to be(false)
  end

  context 'with two certificates of the same name' do
    let(:other) { certificate('Example Root CA') }
    let(:other_fingerprint) { OpenSSL::Digest::SHA1.hexdigest(other.to_der).upcase.scan(%r{..}).join(':') }

    before(:each) do
      allow(transport).to receive(:get_request).with(context, 'security/ssl/truststore').and_return(
        response([{ 'id' => fingerprint, 'fingerprint' => fingerprint, 'pem' => cert.to_pem, 'subjectCommonName' => 'Example Root CA' },
                  { 'id' => other_fingerprint, 'fingerprint' => other_fingerprint, 'pem' => other.to_pem, 'subjectCommonName' => 'Example Root CA' }]),
      )
    end

    it 'reads one resource with both fingerprints, out of sync whichever the manifest gives' do
      resources = provider.get(context, ['Example Root CA'])
      expect(resources.size).to eq(1)
      expect(resources.first[:fingerprints]).to eq([fingerprint, other_fingerprint].sort)
      expect(provider.insync?(context, 'Example Root CA', :pem, resources.first, { pem: other.to_pem })).to be(false)
    end

    it 'keeps the one the manifest gives, without adding it again, and removes the other' do
      expect(transport).not_to receive(:post_request_text)
      expect(transport).to receive(:delete_request).with(context, "security/ssl/truststore/#{fingerprint}").and_return(response(''))
      provider.update(context, 'Example Root CA', { pem: other.to_pem })
    end
  end

  it 'adds the certificate as plain text' do
    other = certificate('Other CA')
    expect(transport).to receive(:post_request_text).with(context, 'security/ssl/truststore', other.to_pem).and_return(response({}))
    provider.create(context, 'Other CA', { pem: other.to_pem })
  end

  it 'refuses a title that is not the subject common name' do
    expect(transport).not_to receive(:post_request_text)
    expect { provider.create(context, 'Wrong name', { pem: certificate('Other CA').to_pem }) }
      .to raise_error(Puppet::ResourceError, %r{subject common name is "Other CA"})
  end

  it 'keeps the old certificate when the new one has another common name' do
    expect(transport).not_to receive(:delete_request)
    expect(transport).not_to receive(:post_request_text)
    expect { provider.update(context, 'Example Root CA', { pem: certificate('Other CA').to_pem }) }
      .to raise_error(Puppet::ResourceError, %r{subject common name is "Other CA"})
  end

  it 'replaces a renewed certificate, adding the new one before removing the old one' do
    renewed = certificate('Example Root CA')
    expect(transport).to receive(:post_request_text).with(context, 'security/ssl/truststore', renewed.to_pem).ordered.and_return(response({}))
    expect(transport).to receive(:delete_request).with(context, "security/ssl/truststore/#{fingerprint}").ordered.and_return(response(''))
    provider.update(context, 'Example Root CA', { pem: renewed.to_pem })
  end

  it 'keeps the old certificate when Nexus refuses the new one' do
    allow(transport).to receive(:post_request_text).and_return(response('refused', success: false))
    expect(transport).not_to receive(:delete_request)
    expect { provider.update(context, 'Example Root CA', { pem: certificate('Example Root CA').to_pem }) }
      .to raise_error(Puppet::ResourceError, 'refused')
  end
end
