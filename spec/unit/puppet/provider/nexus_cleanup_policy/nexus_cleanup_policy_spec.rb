# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusCleanupPolicy')
require 'puppet/provider/nexus_cleanup_policy/nexus_cleanup_policy'

RSpec.describe Puppet::Provider::NexusCleanupPolicy::NexusCleanupPolicy do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:policy) do
    {
      'name' => 'unused', 'format' => '*', 'notes' => nil,
      'criteriaLastBlobUpdated' => 30, 'criteriaLastDownloaded' => 60,
      'retain' => nil, 'sortBy' => nil, 'criteriaReleaseType' => nil, 'criteriaAssetRegex' => nil,
      'inUseCount' => 2, 'repositories' => ['npm']
    }
  end

  context 'with the community edition (no public endpoint)' do
    before(:each) do
      allow(transport).to receive(:get_request).with(context, 'cleanup-policies').and_return(response('', success: false, code: 404))
      allow(transport).to receive(:get_request).with(context, 'cleanup-policies', api: 'internal').and_return(response([policy]))
    end

    it 'reads the policies from the internal endpoint' do
      expect(provider.get(context, ['unused'])).to eq(
        [{ name: 'unused', ensure: 'present', format: '*', notes: nil, last_blob_updated: 30, last_downloaded: 60,
           release_type: nil, asset_regex: nil, retain: nil, sort_by: nil }],
      )
    end

    it 'sends the whole policy, null for the criteria not set' do
      expect(transport).to receive(:post_request).with(
        context, 'cleanup-policies',
        { 'name' => 'old', 'format' => 'docker', 'notes' => nil, 'criteriaLastBlobUpdated' => 60, 'criteriaLastDownloaded' => nil,
          'criteriaReleaseType' => nil, 'criteriaAssetRegex' => 'x.*', 'retain' => nil, 'sortBy' => nil },
        api: 'internal'
      ).and_return(response({}))
      provider.create(context, 'old', { format: 'docker', last_blob_updated: 60, asset_regex: 'x.*' })
    end

    it 'updates and deletes by name' do
      expect(transport).to receive(:put_request).with(context, 'cleanup-policies/unused', hash_including('criteriaLastDownloaded' => 90), api: 'internal')
                                                .and_return(response({}))
      expect(transport).to receive(:delete_request).with(context, 'cleanup-policies/unused', api: 'internal').and_return(response(''))
      provider.update(context, 'unused', { format: '*', last_downloaded: 90 })
      provider.delete(context, 'unused')
    end
  end

  it 'does not take another failure of the public endpoint for the community edition, and fails' do
    allow(transport).to receive(:get_request).with(context, 'cleanup-policies').and_return(response('denied', success: false, code: 401))
    allow(transport).to receive(:get_request).with(context, 'cleanup-policies', api: 'v1').and_return(response('denied', success: false, code: 401))
    expect(transport).not_to receive(:get_request).with(context, 'cleanup-policies', api: 'internal')
    expect { provider.get(context, ['unused']) }.to raise_error(Puppet::ResourceError, 'denied')
  end

  it 'reads an empty note as undef' do
    allow(transport).to receive(:get_request).with(context, 'cleanup-policies').and_return(response([policy.merge('notes' => '')]))
    allow(transport).to receive(:get_request).with(context, 'cleanup-policies', api: 'v1').and_return(response([policy.merge('notes' => '')]))
    expect(provider.get(context, ['unused']).first[:notes]).to be_nil
  end

  it 'uses the public endpoint when it answers (pro edition)' do
    allow(transport).to receive(:get_request).with(context, 'cleanup-policies').and_return(response([policy]))
    allow(transport).to receive(:get_request).with(context, 'cleanup-policies', api: 'v1').and_return(response([policy]))
    expect(provider.get(context, ['unused']).first[:last_downloaded]).to eq(60)
  end

  describe 'insync?' do
    let(:is) { { ensure: 'present', format: '*', last_blob_updated: 30, last_downloaded: 60 } }

    it 'reports a criterion removed from the manifest' do
      result = provider.insync?(context, 'unused', :ensure, is, { ensure: 'present', format: '*', last_downloaded: 60 })
      expect(result).to eq([false, 'no longer set: last_blob_updated'])
    end

    it 'leaves everything else to the default comparison' do
      expect(provider.insync?(context, 'unused', :ensure, is, is)).to be_nil
      expect(provider.insync?(context, 'unused', :last_downloaded, is, is)).to be_nil
      expect(provider.insync?(context, 'unused', :ensure, { ensure: 'absent' }, { ensure: 'present', format: '*' })).to be_nil
    end
  end
end
