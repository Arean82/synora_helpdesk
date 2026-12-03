module RedmineHelpdesk
  # Signed tokens for the public customer portal.
  #
  # A ticket status link contains the ticket id plus this token, so ticket ids
  # can no longer be enumerated to read or reply to arbitrary issues. Tokens
  # are signed with the application secret and expire automatically.
  module PublicToken
    EXPIRES_IN = 90 * 24 * 60 * 60

    class << self
      def generate(issue)
        verifier.generate(issue.id.to_s, expires_in: EXPIRES_IN)
      end

      # Returns the issue referenced by +token+, or nil when the token is
      # missing, tampered with or expired.
      def issue_for(token)
        value = verifier.verified(token.to_s)
        return nil if value.nil?

        Issue.find_by(id: value.to_i)
      end

      private

      def verifier
        Rails.application.message_verifier(:helpdesk_public_portal)
      end
    end
  end
end
