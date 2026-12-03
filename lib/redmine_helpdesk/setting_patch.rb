module RedmineHelpdesk
  # Redmine replaces the whole serialized plugin settings hash with the values
  # posted from the plugin configuration form. The helpdesk keeps its
  # per-project configuration in that same hash, so a plain replacement would
  # silently delete it whenever an administrator saves the global settings page.
  #
  # This patch makes the plugin setting setter preserve those reserved keys.
  module SettingPatch
    def plugin_redmine_helpdesk=(value)
      submitted = value.is_a?(Hash) ? value : {}
      existing = self[:plugin_redmine_helpdesk] || {}
      preserved = {}
      existing.each do |key, item|
        string_key = key.to_s
        next unless string_key.start_with?('project_')

        preserved[string_key] = item
      end
      super(preserved.merge(submitted))
    end
  end
end
