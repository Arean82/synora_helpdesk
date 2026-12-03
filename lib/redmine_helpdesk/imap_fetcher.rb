module RedmineHelpdesk
  # Fetches inbound mail for every helpdesk-enabled project over IMAP.
  #
  # Extracted from the rake task so it can run inside a background job
  # instead of an unbounded thread inside the web process.
  module ImapFetcher
    class << self
      def fetch_all
        settings = Setting.plugin_redmine_helpdesk || {}
        settings.each do |key, config|
          next unless key.to_s.start_with?('project_') && config.is_a?(Hash)
          next unless config['enabled'] == '1'
          next if config['imap_host'].blank? || config['imap_username'].blank?

          project = Project.find_by(id: key.to_s.sub('project_', '').to_i)
          next if project.nil?

          fetch_project(project, config)
        end
      end

      private

      def fetch_project(project, config)
        Redmine::IMAP.check(
          {
            host: config['imap_host'],
            port: (config['imap_port'] || 993).to_i,
            ssl: true,
            username: config['imap_username'],
            password: RedmineHelpdesk::Secret.decrypt(config['imap_password']).to_s,
            folder: 'INBOX'
          },
          {
            issue: { project: project.identifier },
            unknown_user: 'accept',
            no_permission_check: '1'
          }
        )
      rescue => e
        Rails.logger.error(
          "Helpdesk IMAP fetch failed for #{project.identifier}: #{e.class}: #{e.message}"
        )
      end
    end
  end
end
