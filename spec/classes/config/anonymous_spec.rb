# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::anonymous' do
  context 'with defaults' do
    it { is_expected.to compile }

    attributes = {
      'enabled'   => false,
      'userId'    => 'anonymous',
      'realmName' => 'NexusAuthorizingRealm',
    }

    it {
      is_expected.to contain_nexus_setting('security/anonymous').with('attributes' => attributes)
    }

    it 'does not manage the anonymous user' do
      is_expected.to have_nexus_user_resource_count(0)
    end
  end

  context 'with the roles of the anonymous user' do
    let(:params) { { enabled: true, roles: ['anonymous-public'] } }

    it { is_expected.to compile.with_all_deps }

    it 'declares the user in a class it includes, so that the user is not contained in Class[nexus]' do
      is_expected.to contain_class('nexus::config::anonymous::user')
      expect(catalogue.edges.map { |edge| [edge.source.ref, edge.target.ref] }).not_to include(['Class[Nexus::Config::Anonymous]', 'Nexus_user[anonymous]'])
    end

    it 'manages its roles only: no password, names, email address nor status' do
      is_expected.to contain_nexus_user('anonymous').with(ensure: 'present', roles: ['anonymous-public'])
      user = catalogue.resource('Nexus_user', 'anonymous')
      [:password, :first_name, :last_name, :email_address, :status].each { |attribute| expect(user[attribute]).to be_nil }
    end
  end

  context 'with no role' do
    let(:params) { { enabled: true, roles: [] } }

    it 'refuses to manage the user with no role' do
      is_expected.to compile.and_raise_error(%r{parameter 'roles' expects size to be at least 1, got 0})
    end
  end

  context 'with another user' do
    let(:params) { { user_id: 'anon-public', roles: ['anon-public'] } }

    it { is_expected.to contain_nexus_setting('security/anonymous').with_attributes('enabled' => false, 'userId' => 'anon-public', 'realmName' => 'NexusAuthorizingRealm') }
    it { is_expected.to contain_nexus_user('anon-public').with_roles(['anon-public']) }
  end
end
