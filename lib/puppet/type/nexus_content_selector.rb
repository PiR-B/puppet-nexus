# frozen_string_literal: true

require 'puppet/resource_api'

Puppet::ResourceApi.register_type(
  name: 'nexus_content_selector',
  docs: <<~EOS,
    @summary Manage a content selector of nexus repository manager.

    A content selector picks content by an expression in CSEL, the content selector expression language,
    on the format and the path of an asset. A privilege of type repository-content-selector (see
    nexus_privilege) then grants access to the content it picks only, in one repository or in all of them.

    Nexus refuses to delete a selector a privilege still uses: a selector being removed is removed
    after the nexus_privilege resources of the catalog, so a privilege removed or moved to another
    selector in the same run no longer uses it.

    @example The images of one team in the docker repositories
      nexus_content_selector { 'team-images':
        description => 'The images under team/',
        expression  => 'format == "docker" and path =^ "/v2/team/"',
      }
  EOS
  features: ['canonicalize', 'custom_insync', 'simple_get_filter'],
  attributes: {
    ensure: {
      type: 'Enum[present, absent]',
      desc: 'Whether this content selector should be present or absent.',
      default: 'present'
    },
    name: {
      type: 'Pattern[/\A[a-zA-Z0-9\-][a-zA-Z0-9_\-.]*\z/]',
      desc: 'The name of the content selector. Nexus cannot rename one.',
      behaviour: :namevar
    },
    description: {
      type: 'Optional[String[1]]',
      desc: 'A description of the content selector.'
    },
    expression: {
      type: 'String[1]',
      desc: 'The CSEL expression, like format == "raw" and path =^ "/team/". Nexus refuses an invalid one.'
    }
  },
)

# Nexus refuses to delete a selector in use: remove it after the privileges of the catalog, but a
# present one that still names it (Nexus would refuse that anyway; requiring it would make a cycle).
Puppet::Type.type(:nexus_content_selector).autorequire(:nexus_privilege) do
  next [] unless self[:ensure].to_s == 'absent'

  catalog.resources.select do |resource|
    resource.type == :nexus_privilege && (resource[:ensure].to_s == 'absent' || resource[:content_selector] != self[:name])
  end
end
