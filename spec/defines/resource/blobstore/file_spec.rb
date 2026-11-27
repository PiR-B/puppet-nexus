# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::resource::blobstore::file' do
  include ProviderHelpers

  let(:title) { 'docker-hosted' }
  let(:pre_condition) { 'class nexus::service {} include nexus::service' }
  let(:attributes) { catalogue.resource('Nexus_blobstore', 'docker-hosted')[:attributes] }

  it { is_expected.to compile }
  it { is_expected.to contain_nexus_blobstore('docker-hosted').with(ensure: 'present', type: 'file').that_requires('Class[nexus::service]') }

  it 'has no soft quota by default, which removes one set in Nexus' do
    expect(attributes).to eq('softQuota' => nil, 'path' => 'docker-hosted')
  end

  context 'with a soft quota' do
    let(:params) { { path: '/srv/blobs/docker', soft_quota: { 'type' => 'spaceRemainingQuota', 'limit' => 10_737_418_240 } } }

    it 'sends it' do
      expect(attributes).to eq('softQuota' => { 'type' => 'spaceRemainingQuota', 'limit' => 10_737_418_240 }, 'path' => '/srv/blobs/docker')
    end
  end

  ['bogusQuota', 'spaceusedquota'].each do |type|
    context "with the quota type #{type}" do
      let(:params) { { soft_quota: { 'type' => type, 'limit' => 1 } } }

      it { is_expected.to compile.and_raise_error(%r{soft_quota}) }
    end
  end

  it 'manages no compact task by default' do
    is_expected.to have_nexus_task_resource_count(0)
  end

  context 'with a compact schedule' do
    let(:params) { { compact_cron: '0 0 3 ? * SUN' } }

    it 'compacts the blobstore on that schedule, once it exists' do
      is_expected.to contain_nexus_task('Compact blob store docker-hosted').with(
        ensure: 'present',
        type: 'blobstore.compact',
        frequency: 'cron',
        cron_expression: '0 0 3 ? * SUN',
        properties: { 'blobstoreName' => 'docker-hosted' },
      ).that_requires('Nexus_blobstore[docker-hosted]')
    end

    context 'and the blobstore absent' do
      let(:params) { { ensure: 'absent', compact_cron: '0 0 3 ? * SUN' } }

      it 'removes the task before the blobstore' do
        is_expected.to contain_nexus_blobstore('docker-hosted').with(ensure: 'absent')
        is_expected.to contain_nexus_task('Compact blob store docker-hosted')
          .with(ensure: 'absent')
          .without(['type', 'frequency', 'cron_expression', 'properties'])
          .that_comes_before('Nexus_blobstore[docker-hosted]')
      end
    end
  end

  context 'with a quota limit of 0, which Nexus refuses' do
    let(:params) { { soft_quota: { 'type' => 'spaceUsedQuota', 'limit' => 0 } } }

    it { is_expected.to compile.and_raise_error(%r{soft_quota}) }
  end
end
