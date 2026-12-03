# frozen_string_literal: true

require 'spec_helper'

# The order Nexus needs between roles, privileges, content selectors, repositories, blobstores and routing rules
describe 'nexus resource relationships' do
  include ProviderHelpers

  let(:catalog) { Puppet::Resource::Catalog.new }
  let(:push) do
    { type: 'repository-content-selector', format: 'docker', repository: 'docker-hosted', content_selector: 'team-images', actions: ['read'] }
  end

  def add(type, title, attributes = {})
    resource = Puppet::Type.type(type).new({ name: title }.merge(attributes))
    catalog.add_resource(resource)
    resource
  end

  def required_by(resource)
    resource.autorequire(catalog).map { |relationship| relationship.source.ref }
  end

  it 'applies a privilege after the content selector and the repository it names' do
    add(:nexus_content_selector, 'team-images', expression: 'format == "docker"')
    add(:nexus_repository, 'docker-hosted', format: 'docker', type: 'hosted', attributes: {})
    privilege = add(:nexus_privilege, 'team-push', push)
    expect(required_by(privilege)).to contain_exactly('Nexus_content_selector[team-images]', 'Nexus_repository[docker-hosted]')
  end

  it 'gives a privilege being removed no requirement' do
    add(:nexus_content_selector, 'team-images', expression: 'format == "docker"')
    privilege = add(:nexus_privilege, 'team-push', push.merge(ensure: 'absent'))
    expect(required_by(privilege)).to be_empty
  end

  it 'removes a content selector after the privileges of the catalog, but a present one that still names it' do
    selector = add(:nexus_content_selector, 'team-images', ensure: 'absent')
    add(:nexus_privilege, 'old-push', ensure: 'absent')
    add(:nexus_privilege, 'removed-push', push.merge(ensure: 'absent'))
    add(:nexus_privilege, 'moved-push', push.merge(content_selector: 'other-images'))
    add(:nexus_privilege, 'team-push', push)
    expect(required_by(selector)).to contain_exactly('Nexus_privilege[old-push]', 'Nexus_privilege[removed-push]', 'Nexus_privilege[moved-push]')
  end

  it 'gives a present content selector no requirement' do
    selector = add(:nexus_content_selector, 'team-images', expression: 'format == "docker"')
    add(:nexus_privilege, 'team-push', push)
    expect(required_by(selector)).to be_empty
  end

  it 'applies a role after the privileges and the roles it names' do
    add(:nexus_privilege, 'team-push', push)
    add(:nexus_role, 'monitoring', privileges: ['nx-metrics-all'])
    role = add(:nexus_role, 'ci', privileges: ['team-push', 'nx-repository-view-*-*-read'], roles: ['monitoring'])
    expect(required_by(role)).to contain_exactly('Nexus_privilege[team-push]', 'Nexus_role[monitoring]')
  end

  describe 'a role naming the privileges of a repository' do
    def role(privileges, state: 'present')
      add(:nexus_role, 'team', ensure: state, privileges: privileges, roles: [])
    end

    def hosted(title, format, state: 'present')
      add(:nexus_repository, title, ensure: state, format: format, type: 'hosted', attributes: {})
    end

    it 'is applied after the repository, whose privileges Nexus creates with it' do
      hosted('docker-team', 'docker')
      hosted('files', 'raw')
      team = role(['nx-repository-view-docker-docker-team-edit', 'nx-repository-view-docker-docker-team-read', 'nx-metrics-all'])
      expect(required_by(team)).to contain_exactly('Nexus_repository[docker-team]')
    end

    it 'reads the format and the repository of each repository of the catalog, dashes in either' do
      hosted('docker-team', 'docker')
      hosted('team', 'docker')
      hosted('docker', 'docker')
      hosted('ubuntu-noble', 'apt')
      team = role(['nx-repository-view-docker-docker-team-edit', 'nx-repository-admin-apt-ubuntu-noble-*'])
      expect(required_by(team)).to contain_exactly('Nexus_repository[docker-team]', 'Nexus_repository[ubuntu-noble]')
    end

    it 'takes the format of the privileges, maven2 for a maven repository' do
      hosted('maven-releases', 'maven')
      hosted('releases', 'raw')
      team = role(['nx-repository-view-maven2-maven-releases-browse', 'nx-repository-view-raw-releases-read'])
      expect(required_by(team)).to contain_exactly('Nexus_repository[maven-releases]', 'Nexus_repository[releases]')
    end

    it 'names no repository with a wildcard, another format or another kind of privilege' do
      hosted('files', 'raw')
      team = role(['nx-repository-view-*-*-read', 'nx-repository-view-raw-*-browse', 'nx-repository-view-docker-files-read', 'nx-files-read', 'files'])
      expect(required_by(team)).to be_empty
    end

    it 'gives a role being removed no requirement' do
      hosted('files', 'raw')
      expect(required_by(role(['nx-repository-view-raw-files-read'], state: 'absent'))).to be_empty
    end

    it 'does not wait for a repository being removed' do
      hosted('old-files', 'raw', state: 'absent')
      expect(required_by(role(['nx-repository-view-raw-old-files-read']))).to be_empty
    end

    it 'applies the user of that role after it, so the repository, the role and the user in one run' do
      hosted('docker-team', 'docker')
      team = role(['nx-repository-view-docker-docker-team-edit'])
      user = add(:nexus_user, 'team-ci', roles: ['team'])
      expect(required_by(user)).to contain_exactly('Nexus_role[team]')
      expect(required_by(team)).to contain_exactly('Nexus_repository[docker-team]')
    end
  end

  describe 'repositories' do
    def repository(title, attributes, state: 'present')
      add(:nexus_repository, title, ensure: state, format: 'raw', type: 'proxy', attributes: attributes)
    end

    let(:proxy) { { 'storage' => { 'blobStoreName' => 'github' }, 'routingRuleName' => 'github-projects' } }

    it 'applies a repository after its blobstore and its routing rule' do
      add(:nexus_blobstore, 'github', type: 'file', attributes: {})
      add(:nexus_routing_rule, 'github-projects', mode: 'allow', matchers: ['^/a/.*'])
      expect(required_by(repository('github-releases', proxy))).to contain_exactly('Nexus_blobstore[github]', 'Nexus_routing_rule[github-projects]')
    end

    it 'applies a repository after the cleanup policies it names' do
      add(:nexus_cleanup_policy, 'unused', format: '*', last_downloaded: 30)
      expect(required_by(repository('npm', { 'cleanup' => { 'policyNames' => ['unused', 'not-in-the-catalog'] } }))).to contain_exactly('Nexus_cleanup_policy[unused]')
    end

    it 'applies a group after its members' do
      repository('raw-hosted', {})
      repository('github-releases', {})
      group = repository('files', { 'group' => { 'memberNames' => ['raw-hosted', 'github-releases', 'not-in-the-catalog'] } })
      expect(required_by(group)).to contain_exactly('Nexus_repository[raw-hosted]', 'Nexus_repository[github-releases]')
    end

    it 'gives a repository being removed no requirement' do
      add(:nexus_blobstore, 'github', type: 'file', attributes: {})
      expect(required_by(repository('github-releases', proxy, state: 'absent'))).to be_empty
    end

    it 'removes a blobstore after the repositories of the catalog, but a present one that still names it' do
      blobstore = add(:nexus_blobstore, 'github', ensure: 'absent', type: 'file', attributes: {})
      repository('github-releases', proxy, state: 'absent')
      repository('moved', { 'storage' => { 'blobStoreName' => 'other' } })
      repository('still-there', proxy)
      expect(required_by(blobstore)).to contain_exactly('Nexus_repository[github-releases]', 'Nexus_repository[moved]')
    end

    it 'removes a routing rule after the repositories of the catalog, but a present one that still names it' do
      rule = add(:nexus_routing_rule, 'github-projects', ensure: 'absent')
      repository('github-releases', proxy, state: 'absent')
      repository('unrouted', { 'routingRuleName' => nil })
      repository('still-there', proxy)
      expect(required_by(rule)).to contain_exactly('Nexus_repository[github-releases]', 'Nexus_repository[unrouted]')
    end

    it 'removes a cleanup policy after the repositories of the catalog, but a present one that still names it' do
      policy = add(:nexus_cleanup_policy, 'unused', ensure: 'absent')
      repository('npm-old', { 'cleanup' => { 'policyNames' => ['unused'] } }, state: 'absent')
      repository('npm-moved', { 'cleanup' => { 'policyNames' => ['recent'] } })
      repository('npm-none', {})
      repository('npm-still', { 'cleanup' => { 'policyNames' => ['recent', 'unused'] } })
      expect(required_by(policy)).to contain_exactly('Nexus_repository[npm-old]', 'Nexus_repository[npm-moved]', 'Nexus_repository[npm-none]')
    end

    it 'gives a present cleanup policy no requirement' do
      policy = add(:nexus_cleanup_policy, 'unused', format: '*', last_downloaded: 30)
      repository('npm', { 'cleanup' => { 'policyNames' => ['unused'] } })
      expect(required_by(policy)).to be_empty
    end

    it 'switches a repository to another cleanup policy before removing the old one, without a cycle' do
      removed = add(:nexus_cleanup_policy, 'old', ensure: 'absent')
      kept = add(:nexus_cleanup_policy, 'new', format: '*', last_downloaded: 30)
      npm = repository('npm', { 'cleanup' => { 'policyNames' => ['new'] } })
      expect(required_by(npm)).to contain_exactly('Nexus_cleanup_policy[new]')
      expect(required_by(removed)).to contain_exactly('Nexus_repository[npm]')
      expect(required_by(kept)).to be_empty
    end

    it 'gives a present blobstore or routing rule no requirement' do
      blobstore = add(:nexus_blobstore, 'github', type: 'file', attributes: {})
      rule = add(:nexus_routing_rule, 'github-projects', mode: 'allow', matchers: ['^/a/.*'])
      repository('github-releases', proxy)
      expect(required_by(blobstore) + required_by(rule)).to be_empty
    end
  end

  it 'applies a user after the roles it names' do
    add(:nexus_role, 'team-ci', privileges: [])
    user = add(:nexus_user, 'ci', password: 'x', first_name: 'CI', last_name: 'P', email_address: 'ci@example.com', roles: ['team-ci', 'nx-anonymous'])
    expect(required_by(user)).to contain_exactly('Nexus_role[team-ci]')
  end

  it 'applies a task after the repository and the blobstore its properties name' do
    add(:nexus_repository, 'docker-hosted', format: 'docker', type: 'hosted', attributes: {})
    add(:nexus_blobstore, 'docker', type: 'file', attributes: {})
    gc = add(:nexus_task, 'gc', type: 'repository.docker.gc', frequency: 'manual', properties: { 'repositoryName' => 'docker-hosted' })
    compact = add(:nexus_task, 'compact', type: 'blobstore.compact', frequency: 'manual', properties: { 'blobstoreName' => 'docker' })
    expect(required_by(gc)).to contain_exactly('Nexus_repository[docker-hosted]')
    expect(required_by(compact)).to contain_exactly('Nexus_blobstore[docker]')
  end

  it 'applies a repository webhook after its repository' do
    add(:nexus_repository, 'docker-hosted', format: 'docker', type: 'hosted', attributes: {})
    webhook = add(:nexus_repository_webhook, 'images', repository: 'docker-hosted', events: ['component'], url: 'https://hooks.example.com/a')
    expect(required_by(webhook)).to contain_exactly('Nexus_repository[docker-hosted]')
  end

  context 'with an LDAP server and certificates of the truststore' do
    def ldap(attributes = {})
      add(:nexus_ldap_server, 'directory', { protocol: 'ldaps', host: 'ldap.example.com', port: 636, search_base: 'dc=example,dc=com' }.merge(attributes))
    end

    before(:each) do
      add(:nexus_truststore_certificate, 'ldap-ca', pem: 'pem')
      add(:nexus_truststore_certificate, 'old-ca', ensure: 'absent')
    end

    it 'applies a server that checks its certificate against the truststore after the certificates added to it' do
      expect(required_by(ldap(use_trust_store: true))).to contain_exactly('Nexus_truststore_certificate[ldap-ca]')
    end

    it 'gives a server that does not use the truststore, or is being removed, no requirement' do
      expect(required_by(ldap(use_trust_store: false))).to be_empty
      catalog.remove_resource(catalog.resource('Nexus_ldap_server[directory]'))
      expect(required_by(ldap(use_trust_store: true, ensure: 'absent'))).to be_empty
    end
  end
end
