# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::repository::raw::proxy' do
  let(:title) { 'github-releases' }
  let(:params) { { proxy_remote_url: 'https://github.com', proxy_content_max_age: -1, cleanup_policy_names: ['unused'] } }
  let(:attributes) { catalogue.resource('Nexus_repository', 'github-releases')[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_repository('github-releases').with(ensure: 'present', format: 'raw', type: 'proxy') }

  it 'sets the storage, the remote, the content disposition and the cleanup policies' do
    expect(attributes['storage']).to eq('blobStoreName' => 'github-releases', 'strictContentTypeValidation' => true)
    expect(attributes['proxy']).to eq('remoteUrl' => 'https://github.com', 'contentMaxAge' => -1, 'metadataMaxAge' => 1440)
    expect(attributes['raw']).to eq('contentDisposition' => 'ATTACHMENT')
    expect(attributes['cleanup']).to eq('policyNames' => ['unused'])
    expect(attributes['httpClient']).to include('blocked' => false, 'autoBlock' => true, 'authentication' => nil)
  end

  context 'with credentials and a content disposition' do
    let(:params) do
      { proxy_remote_url: 'https://files.example.com', content_disposition: 'INLINE',
        authentication: { 'type' => 'username', 'username' => 'reader', 'password' => 'secret' } }
    end

    let(:repository) { catalogue.resource('Nexus_repository', 'github-releases') }

    it 'sends them, the password as a secret, never compared nor shown' do
      expect(attributes['raw']).to eq('contentDisposition' => 'INLINE')
      expect(attributes['httpClient']['authentication']).to eq('type' => 'username', 'username' => 'reader', 'password' => nil)
      expect(repository[:secrets]).to eq('httpClient' => { 'authentication' => { 'password' => 'secret' } })
      expect(repository.sensitive_parameters).to include(:secrets)
    end
  end

  context 'with a routing rule' do
    let(:params) { { proxy_remote_url: 'https://github.com', routing_rule: 'github-projects' } }

    it { expect(attributes['routingRuleName']).to eq('github-projects') }
  end

  it 'has no routing rule and no secret by default' do
    expect(attributes['routingRuleName']).to be_nil
    expect(catalogue.resource('Nexus_repository', 'github-releases')[:secrets]).to be_nil
  end

  context 'with a max age below -1' do
    let(:params) { { proxy_remote_url: 'https://github.com', proxy_content_max_age: -2 } }

    it { is_expected.to compile.and_raise_error(%r{proxy_content_max_age}) }
  end

  context 'with the cleanup policy in the catalog' do
    let(:pre_condition) { "@nexus_cleanup_policy { 'unused': format => '*', last_downloaded => 30 }" }

    it 'names it, and leaves the order to nexus_repository: no collector, which would realize a virtual one' do
      expect(attributes['cleanup']).to eq('policyNames' => ['unused'])
      is_expected.not_to contain_nexus_cleanup_policy('unused')
    end
  end
end
