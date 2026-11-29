# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_role',
  docs: <<~EOS,
        @summary Manage nexus repository roles
        ```puppet
        nexus_role { 'reader':
          ensure      => 'present',
          description => 'read access to raw repository',
          privileges  => ['nx-repository-view-raw-*-read'],
          roles       => [],
        }
        ```

        The privileges and the roles are compared in any order. The nexus_privilege and nexus_role
        resources a role names are applied before it, and so is the nexus_repository whose own
        privileges it names (nx-repository-view-<format>-<repository>-<action>, nx-repository-admin-...),
        which Nexus creates with the repository:

        ```puppet
        nexus::resource::blobstore::file { 'docker-team': }

        nexus::resource::repository::docker::hosted { 'docker-team':
          storage_blob_store_name => 'docker-team',
        }

        nexus_role { 'docker-team-write':
          privileges => ['nx-repository-view-docker-docker-team-read', 'nx-repository-view-docker-docker-team-edit'],
          roles      => [],
        }
        ```
  EOS
  features: ['canonicalize'],
  # Nexus refuses a role naming a privilege or a role that does not exist
  autorequire: {
    nexus_privilege: '$privileges',
    nexus_role: '$roles'
  },
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this resource should be present or absent on the target system.',
      default: 'present'
    },
    id: {
      type: 'String',
      desc: 'The id of the role',
      behaviour: :namevar
    },
    source: {
      type: 'Optional[String]',
      desc: 'The source of the role. Like local or LDAP'
    },
    name: {
      type: 'Optional[String]',
      desc: 'Puppet takes name as the id: leave it out, or set it to the id (another value changes the id).',
    },
    description: {
      type: 'Optional[String]',
      desc: 'The description of the role.'
    },
    read_only: {
      type: 'Optional[Boolean]',
      desc: 'Define as read only.'
    },
    privileges: {
      type: 'Optional[Array[String]]',
      desc: 'The privileges the role should have'
    },
    roles: {
      type: 'Optional[Array[String]]',
      desc: 'Other roles the new role should have'
    }
  },
)

# Nexus creates the privileges of a repository with it (nx-repository-view-<format>-<repository>-<action>,
# nx-repository-admin-...) and refuses a role naming one that does not exist yet: a present role is
# applied after the present nexus_repository resources of the catalog whose privileges it names. The
# format and the repository may both contain dashes, so each repository of the catalog is matched with
# its own format (the privileges of a maven repository say maven2); a wildcard (nx-repository-view-*-*-read)
# names none. Nothing requires a repository after a role, so this makes no cycle.
Puppet::Type.type(:nexus_role).instance_eval do
  privilege_formats = { 'maven' => 'maven2' }.freeze

  autorequire(:nexus_repository) do
    next [] if self[:ensure].to_s == 'absent'

    # "<format>-<repository>" of each repository privilege the role names
    scopes = [self[:privileges]].flatten.compact.filter_map do |privilege|
      privilege.to_s[%r{\Anx-repository-(?:view|admin)-(.+)-[^-]+\z}, 1]
    end
    next [] if scopes.empty?

    catalog.resources.select { |resource|
      next false unless resource.type == :nexus_repository && resource[:ensure].to_s != 'absent'

      format = resource[:format]&.to_s
      formats = [format, privilege_formats[format]].compact
      scopes.any? do |scope|
        prefix = scope.delete_suffix("-#{resource[:name]}")
        # a repository without a format (not valid for a present one) matches any format
        prefix != scope && !prefix.empty? && (formats.empty? || formats.include?(prefix))
      end
    }.map(&:title)
  end
end
