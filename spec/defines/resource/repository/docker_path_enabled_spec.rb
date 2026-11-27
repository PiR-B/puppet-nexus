# frozen_string_literal: true

require 'spec_helper'

['proxy', 'hosted', 'group'].each do |kind|
  describe "nexus::resource::repository::docker::#{kind}" do
    let(:title) { 'docker' }
    let(:base_params) do
      case kind
      when 'proxy' then { proxy_remote_url: 'https://registry-1.docker.io' }
      when 'group' then { group_member_names: [] }
      else {}
      end
    end
    let(:docker) { catalogue.resource('Nexus_repository', 'docker')[:attributes]['docker'] }

    context 'with path based routing' do
      let(:params) { base_params.merge(docker_path_enabled: true) }

      it { expect(docker['pathEnabled']).to be(true) }
    end

    context 'with path based routing and a port' do
      let(:params) { base_params.merge(docker_path_enabled: true, docker_http_port: 8082) }

      it { is_expected.to compile.and_raise_error(%r{docker_path_enabled cannot be combined}) }
    end

    context 'with defaults' do
      let(:params) { base_params }

      it 'does not send path based routing, so Nexus keeps its own value' do
        expect(docker).not_to have_key('pathEnabled')
      end
    end
  end
end

describe 'nexus::resource::repository::docker::hosted' do
  let(:title) { 'docker' }
  let(:storage) { catalogue.resource('Nexus_repository', 'docker')[:attributes]['storage'] }

  context 'with the latest policy' do
    let(:params) { { storage_latest_policy: true } }

    it { expect(storage['latestPolicy']).to be(true) }
  end
end
