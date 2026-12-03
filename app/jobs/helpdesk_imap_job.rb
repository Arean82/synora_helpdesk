# Fetches helpdesk IMAP mail in the background.
#
# A cache based lock keeps concurrent workers (and repeated cron runs) from
# importing the same messages twice.
class HelpdeskImapJob < ApplicationJob
  queue_as :default

  LOCK_KEY = 'helpdesk:imap:fetch'.freeze
  LOCK_TTL = 10 * 60 # seconds

  def perform
    return false unless acquire_lock

    begin
      RedmineHelpdesk::ImapFetcher.fetch_all
      true
    ensure
      Rails.cache.delete(LOCK_KEY)
    end
  end

  private

  def acquire_lock
    Rails.cache.write(
      LOCK_KEY,
      "#{Socket.gethostname}:#{Process.pid}",
      unless_exist: true,
      expires_in: LOCK_TTL
    )
  end
end
