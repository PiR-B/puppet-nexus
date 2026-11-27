# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_privilege',
  docs: <<~EOS,
    @summary Manage a custom privilege of nexus repository manager.

    A role (see nexus_role) combines privileges. Next to the built-in ones, a custom privilege can
    grant some actions only: on one repository (repository-view, repository-admin), on the content
    a selector picks in a repository (repository-content-selector, see nexus_content_selector), on
    a part of Nexus like the metrics (application), on a script (script), or on a permission
    string (wildcard).

    Each type takes its own attributes:

    | type                        | attributes                                            |
    | --------------------------- | ----------------------------------------------------- |
    | application                 | actions, domain                                       |
    | repository-admin            | actions, format, repository                           |
    | repository-content-selector | actions, format, repository, content_selector         |
    | repository-view             | actions, format, repository                           |
    | script                      | actions, script_name                                  |
    | wildcard                    | pattern                                               |

    Nexus refuses a repository or a content selector that does not exist, and a format other than
    the repository's: a privilege is applied after the nexus_repository and the nexus_content_selector
    it names. A role naming a privilege is applied after it. The built-in privileges (nx-...) are read-only.

    A privilege cannot change its type in Nexus: a new type deletes the privilege and creates it again,
    which takes it out of the roles that have it. A nexus_role of the catalog that names it gets it back
    in the same run.

    @example Read the metrics only (for a monitoring system scraping Nexus)
      nexus_privilege { 'metrics-read':
        type        => 'application',
        description => 'Read the metrics',
        domain      => 'metrics',
        actions     => ['read'],
      }

    @example Push the images of one team to one docker repository
      nexus_content_selector { 'team-images':
        expression => 'format == "docker" and path =^ "/v2/team/"',
      }

      nexus_privilege { 'team-images-push':
        type             => 'repository-content-selector',
        format           => 'docker',
        repository       => 'docker-hosted',
        content_selector => 'team-images',
        actions          => ['browse', 'read', 'edit', 'add'],
      }
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this privilege should be present or absent.',
      default: 'present'
    },
    name: {
      type: 'Pattern[/\A[a-zA-Z0-9\-][a-zA-Z0-9_\-.]*\z/]',
      desc: 'The name of the privilege, which roles use. Nexus cannot rename one.',
      behaviour: :namevar
    },
    type: {
      type: "Enum['application', 'repository-admin', 'repository-content-selector', 'repository-view', 'script', 'wildcard']",
      desc: 'The type of the privilege, which sets the attributes it takes.'
    },
    description: {
      type: 'Optional[String[1]]',
      desc: 'A description of the privilege.'
    },
    actions: {
      type: "Optional[Array[Enum['browse', 'read', 'edit', 'add', 'delete', 'run', 'start', 'stop', 'associate', 'disassociate', 'all'], 1]]",
      desc: 'The actions granted, in any order: browse, read, edit, add and delete (BREAD), all, and for some domains run, start, stop, associate or disassociate. Every type but wildcard.'
    },
    format: {
      type: 'Optional[String[1]]',
      desc: "The repository format, like docker or raw, or '*' for all formats. Repository types."
    },
    repository: {
      type: 'Optional[String[1]]',
      desc: "The name of the repository, or '*' for all repositories of the format. Repository types."
    },
    content_selector: {
      type: 'Optional[String[1]]',
      desc: 'The name of the content selector. Type repository-content-selector.'
    },
    domain: {
      type: 'Optional[String[1]]',
      desc: "The part of Nexus, like metrics, blobstores or users, or '*' for all of them. Type application."
    },
    script_name: {
      type: 'Optional[String[1]]',
      desc: 'The name of the script. Type script.'
    },
    pattern: {
      type: 'Optional[String[1]]',
      desc: 'The permission string, colon separated, like nexus:metrics:read. Type wildcard.'
    }
  },
)

# Nexus refuses a repository or a content selector that does not exist yet: a privilege is applied
# after the ones it names. Puppet skips an automatic relationship a relationship in the manifest contradicts.
Puppet::Type.type(:nexus_privilege).instance_eval do
  {
    nexus_content_selector: :content_selector,
    nexus_repository: :repository,
  }.each do |type, attribute|
    autorequire(type) { (self[:ensure].to_s == 'absent') ? [] : [self[attribute]].compact }
  end
end
