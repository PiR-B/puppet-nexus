# frozen_string_literal: true

require 'spec_helper'

describe 'nexus::config::vmoptions' do
  let(:pre_condition) { "class nexus::package { $install_dir = '/opt/sonatype/nexus-3.98.3-01' } include nexus::package" }

  it 'manages nothing by default' do
    is_expected.to have_file_line_resource_count(0)
  end

  context 'with the heap' do
    let(:params) { { heap_min: '4g', heap_max: '4g' } }

    it 'sets the options in the nexus.vmoptions of the installation' do
      is_expected.to contain_file_line('nexus-vmoptions -Xms').with(path: '/opt/sonatype/nexus-3.98.3-01/bin/nexus.vmoptions', match: '^-Xms', line: '-Xms4g')
      is_expected.to contain_file_line('nexus-vmoptions -Xmx').with(line: '-Xmx4g')
      is_expected.to have_file_line_resource_count(2)
    end
  end

  context 'with the direct memory and a file' do
    let(:params) { { max_direct_memory: '2703m', file: '/opt/nexus/bin/nexus.vmoptions' } }

    it { is_expected.to contain_file_line('nexus-vmoptions -XX:MaxDirectMemorySize=').with(path: '/opt/nexus/bin/nexus.vmoptions', line: '-XX:MaxDirectMemorySize=2703m') }
  end

  context 'with a size Java does not read' do
    let(:params) { { heap_max: '4 GB' } }

    it { is_expected.to compile.and_raise_error(%r{heap_max}) }
  end
end
