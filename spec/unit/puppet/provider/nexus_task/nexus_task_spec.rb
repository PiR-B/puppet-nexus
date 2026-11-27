# frozen_string_literal: true

require 'spec_helper'

ensure_module_defined('Puppet::Provider::NexusTask')
require 'puppet/provider/nexus_task/nexus_task'

RSpec.describe Puppet::Provider::NexusTask::NexusTask do
  include ProviderHelpers

  subject(:provider) { described_class.new }

  let(:tasks) do
    {
      'items' => [
        { 'id' => 'a1', 'name' => 'Compact npm', 'type' => 'blobstore.compact', 'enabled' => true, 'alertEmail' => nil,
          'notificationCondition' => 'FAILURE', 'schedule' => 'advanced', 'cronExpression' => '0 0 2 * * ?',
          'properties' => { 'blobstoreName' => 'npm', 'blobsOlderThan' => '5' } },
        { 'id' => 'b2', 'name' => 'Rebuild', 'type' => 'repository.rebuild-index', 'enabled' => false, 'alertEmail' => 'ops@example.com',
          'notificationCondition' => 'SUCCESS_FAILURE', 'schedule' => 'manual', 'cronExpression' => nil, 'properties' => {} },
        { 'id' => 'c3', 'name' => 'Daily', 'type' => 'blobstore.compact', 'enabled' => true, 'alertEmail' => '',
          'notificationCondition' => 'FAILURE', 'schedule' => 'daily', 'cronExpression' => nil, 'properties' => {} },
      ],
    }
  end

  before(:each) do
    allow(transport).to receive(:get_request).with(context, 'tasks').and_return(response(tasks))
  end

  it 'reads a cron schedule, which Nexus returns as advanced' do
    expect(provider.get(context, ['Compact npm'])).to eq(
      [{ name: 'Compact npm', ensure: 'present', type: 'blobstore.compact', enabled: true, alert_email: nil,
         notification_condition: 'FAILURE', frequency: 'cron', cron_expression: '0 0 2 * * ?',
         properties: { 'blobstoreName' => 'npm', 'blobsOlderThan' => '5' } }],
    )
    expect(provider.get(context, ['Rebuild']).first).to include(frequency: 'manual', cron_expression: nil)
  end

  it 'reads a task scheduled another way, so a manifest can take it over' do
    expect(provider.get(context, ['Daily']).first).to include(frequency: 'daily', alert_email: nil)
  end

  it 'refuses to set a schedule other than manual or cron, or an inconsistent one' do
    expect(transport).not_to receive(:post_request)
    expect { provider.create(context, 'x', { type: 'blobstore.compact', frequency: 'daily' }) }
      .to raise_error(Puppet::ResourceError, %r{frequency daily cannot be set})
    expect { provider.create(context, 'x', { type: 'blobstore.compact', frequency: 'cron' }) }
      .to raise_error(Puppet::ResourceError, %r{cron_expression is required})
    expect { provider.create(context, 'x', { type: 'blobstore.compact', frequency: 'manual', cron_expression: '0 0 2 * * ?' }) }
      .to raise_error(Puppet::ResourceError, %r{only used with frequency cron})
  end

  it 'turns the properties into strings, as Nexus stores them' do
    resources = provider.canonicalize(context, [{ name: 'gc', properties: { 'deployOffset' => 24, 'repositoryName' => '*' } }])
    expect(resources.first[:properties]).to eq('deployOffset' => '24', 'repositoryName' => '*')
  end

  it 'refuses a present task without a type' do
    expect { provider.canonicalize(context, [{ name: 'x', ensure: 'present', frequency: 'manual', properties: {} }]) }
      .to raise_error(Puppet::ResourceError, 'nexus_task[x]: type is required for a present task')
    expect(transport).not_to receive(:post_request)
    expect { provider.create(context, 'x', { frequency: 'manual' }) }.to raise_error(Puppet::ResourceError, %r{type is required})
  end

  it 'takes a task being removed without a type' do
    expect(provider.canonicalize(context, [{ name: 'x', ensure: 'absent', properties: {} }])).to eq([{ name: 'x', ensure: 'absent', properties: {} }])
    expect(Puppet::Type.type(:nexus_task).type_definition.attributes[:type][:type]).to eq('Optional[String[1]]')
  end

  it 'creates a task with its schedule' do
    expect(transport).to receive(:post_request).with(
      context, 'tasks',
      { 'type' => 'blobstore.compact', 'name' => 'Compact pypi', 'enabled' => true, 'alertEmail' => nil,
        'notificationCondition' => 'FAILURE', 'frequency' => { 'schedule' => 'cron', 'cronExpression' => '0 0 3 * * ?' },
        'properties' => { 'blobstoreName' => 'pypi' } }
    ).and_return(response({}))
    provider.create(context, 'Compact pypi', { type: 'blobstore.compact', enabled: true, notification_condition: 'FAILURE',
                                               frequency: 'cron', cron_expression: '0 0 3 * * ?', properties: { 'blobstoreName' => 'pypi' } })
  end

  it 'sends null for a property no longer in the manifest, which Nexus would keep otherwise' do
    expect(transport).to receive(:put_request).with(
      context, 'tasks/a1', hash_including('properties' => { 'blobstoreName' => 'npm', 'blobsOlderThan' => nil })
    ).and_return(response({}))
    provider.update(context, 'Compact npm', { type: 'blobstore.compact', enabled: true, notification_condition: 'FAILURE',
                                              frequency: 'manual', properties: { 'blobstoreName' => 'npm' } })
  end

  it 'fails for a task that is not found' do
    expect(transport).not_to receive(:put_request)
    expect { provider.update(context, 'Unknown', { type: 'blobstore.compact', frequency: 'manual' }) }
      .to raise_error(Puppet::ResourceError, 'task Unknown not found')
  end

  it 'fails with what Nexus refuses' do
    allow(transport).to receive(:post_request).and_return(response("Property 'deployOffset' not found", success: false))
    expect { provider.create(context, 'gc', { type: 'repository.docker.gc', frequency: 'manual' }) }
      .to raise_error(Puppet::ResourceError, %r{deployOffset})
  end

  it 'updates by id, without the type, which the rest api refuses' do
    expect(transport).to receive(:put_request).with(context, 'tasks/a1', hash_excluding('type')).and_return(response({}))
    provider.update(context, 'Compact npm', { type: 'blobstore.compact', enabled: true, notification_condition: 'FAILURE',
                                              frequency: 'manual', properties: { 'blobstoreName' => 'npm' } })
  end

  it 'deletes by id, and does nothing for a task that is gone' do
    expect(transport).to receive(:delete_request).with(context, 'tasks/b2').and_return(response(''))
    provider.delete(context, 'Rebuild')
    provider.delete(context, 'Unknown')
  end

  it 'names the other changes when an attribute is removed, which Puppet then does not report' do
    is = { ensure: 'present', alert_email: 'ops@example.com', enabled: true, properties: { 'lastUsed' => '10' } }
    should = { ensure: 'present', enabled: true, properties: { 'lastUsed' => '11' } }
    expect(provider.insync?(context, 'Rebuild', :ensure, is, should)).to eq([false, 'no longer set: alert_email; also changed: properties'])
  end

  it 'reports an optional attribute removed from the manifest' do
    is = { ensure: 'present', alert_email: 'ops@example.com', cron_expression: nil }
    expect(provider.insync?(context, 'Rebuild', :ensure, is, { ensure: 'present' })).to eq([false, 'no longer set: alert_email'])
    expect(provider.insync?(context, 'Rebuild', :enabled, is, { ensure: 'present' })).to be_nil
  end
end
