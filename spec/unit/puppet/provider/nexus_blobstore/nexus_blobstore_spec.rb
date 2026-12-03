# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusBlobstore')
require 'puppet/provider/nexus_blobstore/nexus_blobstore'

RSpec.describe Puppet::Provider::NexusBlobstore::NexusBlobstore do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  def insync(is_attributes, should_attributes)
    provider.insync?(context, 'store', :attributes, { attributes: is_attributes }, { attributes: should_attributes })
  end

  it 'leaves ensure to the default comparison, so a missing blobstore is created' do
    expect(provider.insync?(context, 'store', :ensure, { ensure: 'absent' }, { ensure: 'present' })).to be_nil
  end

  it 'compares the attributes' do
    expect(insync({ 'path' => '/srv/a', 'softQuota' => nil }, { 'path' => '/srv/a', 'softQuota' => nil })).to be(true)
    expect(insync({ 'path' => '/srv/a', 'softQuota' => nil }, { 'path' => '/srv/b', 'softQuota' => nil })).to be(false)
  end

  it 'ignores the fields Nexus returns without the manifest setting them' do
    is = { 'name' => 's3', 'bucketConfiguration' => { 'bucket' => { 'name' => 'b', 'prefix' => '' } } }
    expect(insync(is, { 'bucketConfiguration' => { 'bucket' => { 'name' => 'b' } } })).to be(true)
    expect(insync(is, { 'bucketConfiguration' => { 'bucket' => { 'name' => 'c' } } })).to be(false)
  end

  it 'ignores the S3 secret access key, which Nexus does not return' do
    is = { 'bucketConfiguration' => { 'bucketSecurity' => { 'accessKeyId' => 'id' } } }
    should = { 'bucketConfiguration' => { 'bucketSecurity' => { 'accessKeyId' => 'id', 'secretAccessKey' => 'secret' } } }
    expect(insync(is, should)).to be(true)
  end

  it 'matches a path inside the Nexus blobs directory, which Nexus returns relative' do
    expect(insync({ 'path' => 'npm' }, { 'path' => '/opt/sonatype-work/nexus3/blobs/npm' })).to be(true)
    expect(insync({ 'path' => 'npm' }, { 'path' => '/opt/sonatype-work/nexus3/blobs/pypi' })).to be(false)
  end

  it 'compares the secrets, which Nexus does not return, with the ones last sent' do
    secrets = Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'bucketConfiguration' => { 'bucketSecurity' => { 'secretAccessKey' => 'secret' } } })
    rotated = Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'bucketConfiguration' => { 'bucketSecurity' => { 'secretAccessKey' => 'rotated' } } })
    expect(provider.insync?(context, 'store', :secrets, {}, { secrets: secrets })).to eq([false, PuppetX::Nexus::SentSecrets::UNRECORDED])
    allow(transport).to receive(:put_request).and_return(response({}))
    provider.update(context, 'store', { type: 's3', attributes: {}, secrets: secrets })
    expect(provider.insync?(context, 'store', :secrets, {}, { secrets: secrets })).to be(true)
    expect(provider.insync?(context, 'store', :secrets, {}, { secrets: rotated })).to eq([false, PuppetX::Nexus::SentSecrets::CHANGED])
    expect(provider.insync?(context, 'store', :secrets, {}, {})).to be(true)
  end

  it 'sends the secrets merged into the attributes' do
    expect(transport).to receive(:put_request).with(
      context, 'blobstores/s3/store',
      { 'bucketConfiguration' => { 'bucketSecurity' => { 'accessKeyId' => 'id', 'secretAccessKey' => 'secret' } } }
    ).and_return(response({}))
    provider.update(context, 'store', {
                      type: 's3',
                      attributes: { 'bucketConfiguration' => { 'bucketSecurity' => { 'accessKeyId' => 'id' } } },
                      secrets: Puppet::Pops::Types::PSensitiveType::Sensitive.new({ 'bucketConfiguration' => { 'bucketSecurity' => { 'secretAccessKey' => 'secret' } } }),
                    })
  end
end
