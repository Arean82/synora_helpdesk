namespace :redmine do
  namespace :helpdesk do
    desc 'Enqueue the IMAP fetch job for all Helpdesk-enabled projects (run it from cron)'
    task :fetch_imap => :environment do
      begin
        HelpdeskImapJob.perform_later
        puts 'Helpdesk IMAP fetch job enqueued.'
      rescue => e
        Rails.logger.warn(
          "Helpdesk IMAP job could not be enqueued (#{e.class}: #{e.message}); running inline."
        )
        HelpdeskImapJob.perform_now
        puts 'Helpdesk IMAP fetch finished (inline).'
      end
    end
  end
end
