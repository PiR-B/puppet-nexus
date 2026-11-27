# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::repository::composer::proxy' do
  let(:title) { 'composer-proxy' }
  let(:params) { { proxy_remote_url: 'https://repo.packagist.org', cleanup_policy_names: ['unused'] } }
  let(:attributes) { catalogue.resource('Nexus_repository', 'composer-proxy')[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_repository('composer-proxy').with(ensure: 'present', format: 'composer', type: 'proxy') }

  it 'sets the storage, the remote and the cleanup policies' do
    expect(attributes['storage']).to eq('blobStoreName' => 'composer-proxy', 'strictContentTypeValidation' => true)
    expect(attributes['proxy']).to eq('remoteUrl' => 'https://repo.packagist.org', 'contentMaxAge' => 1440, 'metadataMaxAge' => 1440)
    expect(attributes['cleanup']).to eq('policyNames' => ['unused'])
  end

  context 'with the cleanup policy in the catalog' do
    let(:pre_condition) { "@nexus_cleanup_policy { 'unused': format => '*', last_downloaded => 30 }" }

    it 'names it, and leaves the order to nexus_repository: no collector, which would realize a virtual one' do
      expect(attributes['cleanup']).to eq('policyNames' => ['unused'])
      is_expected.not_to contain_nexus_cleanup_policy('unused')
    end
  end
end
