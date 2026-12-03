class CreateHelpdeskCsatRatings < ActiveRecord::Migration[5.2]
  def self.up
    unless table_exists?(:helpdesk_csat_ratings)
      create_table :helpdesk_csat_ratings do |t|
        t.integer :issue_id, :null => false
        t.string :rating, :null => false, :limit => 20
        t.datetime :created_on, :null => false
      end
      add_index :helpdesk_csat_ratings, :issue_id, :unique => true
    end
    purge_legacy_csat_settings
  end

  def self.down
    drop_table :helpdesk_csat_ratings if table_exists?(:helpdesk_csat_ratings)
  end

  # CSAT ratings used to be kept as "csat_<issue_id>" keys inside the plugin
  # settings hash. They now live in their own table.
  def self.purge_legacy_csat_settings
    settings = Setting.plugin_redmine_helpdesk
    return unless settings.is_a?(Hash)

    cleaned = settings.reject { |key, _value| key.to_s.start_with?('csat_') }
    Setting.plugin_redmine_helpdesk = cleaned if cleaned.size != settings.size
  end
end
