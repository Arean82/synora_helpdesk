module RedmineHelpdesk
  module MailHandlerPatch
    def self.included(base) # :nodoc:
      base.send(:include, InstanceMethods)

      base.class_eval do
        unless method_defined?(:dispatch_to_default_without_helpdesk)
          alias_method :dispatch_to_default_without_helpdesk, :dispatch_to_default
          alias_method :dispatch_to_default, :dispatch_to_default_with_helpdesk
        end
        # needed for reopening a closed issue
        unless method_defined?(:receive_issue_reply_without_helpdesk)
          alias_method :receive_issue_reply_without_helpdesk, :receive_issue_reply
          alias_method :receive_issue_reply, :receive_issue_reply_with_helpdesk
        end
      end
    end

    module InstanceMethods
      private
      # Overrides the dispatch_to_default method to
      # set the owner-email of a new issue created by
      # an email request
      def dispatch_to_default_with_helpdesk
        issue = receive_issue
        issue.reload # prevent ActiveRecord::StaleObjectError
        roles = if issue.author.class == AnonymousUser
          Role.where(builtin: issue.author.id)
        else
          issue.author.roles_for_project(issue.project)
        end
        # add owner-email only if the author has assigned some role with
        # permission treat_user_as_supportclient enabled
        if issue.author.type.eql?("AnonymousUser") || roles.any? {|role| role.allowed_to?(:treat_user_as_supportclient) }
          sender_email = @email.from.first

          # any cc handling needed?
          cc_handling = custom_field_value(issue.project, 'cc-handling')
          if @email.cc.present? && cc_handling && cc_handling.value == '1'
            carbon_copy = @email[:cc].formatted.join(', ')
            copy_to = custom_field_value(issue, 'copy-to')
            if copy_to.nil?
              copy_to_field = CustomField.find_by(name: 'copy-to')
              copy_to = CustomValue.new(customized: issue, custom_field: copy_to_field) if copy_to_field
            end
            if copy_to
              existing = copy_to.value.to_s.split(',').map(&:strip).reject(&:blank?)
              incoming = @email[:cc].formatted.map(&:strip).reject(&:blank?)
              copy_to.value = (existing + incoming).uniq.join(', ')
              copy_to.save( validate: false ) # skip validation!
            end
          else
            carbon_copy = nil
          end
          
          issue.description = email_details + issue.description
          issue.save( validate: false ) # skip validation!
          
          owner_value = custom_field_value(issue, 'owner-email')
          if owner_value.nil?
            owner_field = CustomField.find_by(name: 'owner-email')
            owner_value = CustomValue.new(customized: issue, custom_field: owner_field) if owner_field
          end
          if owner_value.nil?
            # No owner-email field on this tracker: reply to the mail sender.
          elsif owner_value.value.to_s.strip.empty?
            owner_value.value = sender_email
            owner_value.save( validate: false ) # skip validation!
          else
            # Email owner field was already set by some preprocess hooks.
            # So now we need to send message to another recepient.
            sender_email = owner_value.value.to_s.strip
          end
          
          # regular email sending to known users is done
          # on the first issue.save. So we need to send
          # the notification email to the supportclient
          # on our own.
          HelpdeskMailer.email_to_supportclient(
            issue, {
              recipient:   sender_email,
              carbon_copy: carbon_copy
            }
          ).deliver_now
        end
        after_dispatch_to_default_hook issue
        return issue
      end

      # let other plugins the chance to override this
      # method to hook into dispatch_to_default
      def after_dispatch_to_default_hook(issue)
      end

      # Overrides the receive_issue_reply method
      def receive_issue_reply_with_helpdesk(issue_id, from_journal=nil)
        issue = Issue.find_by_id(issue_id)
        return unless issue

        # reopening a closed issues by email
        custom_value = custom_field_value(issue.project,'reopen-issues-with')
        if issue.closed? && custom_value.present? && custom_value.value.present?
          status_id = IssueStatus.where("name = ?", custom_value.value).try(:first).try(:id)
          unless status_id.nil?
            issue.status_id = status_id
            issue.save
          end
        end

        # call original method
        receive_issue_reply_without_helpdesk(issue_id, from_journal)

        # store email-details before each note
        last_journal = issue.last_journal_id ? Journal.find_by(id: issue.last_journal_id) : nil
        if last_journal && last_journal.notes.present?
          last_journal.notes = email_details + last_journal.notes
          last_journal.save
        end

        return last_journal
      end

      # Returns the CustomValue of +customized+ for the field +name+,
      # or nil when the field or the stored value does not exist.
      def custom_field_value(customized, name)
        custom_field = CustomField.find_by(name: name)
        return nil if custom_field.nil? || customized.nil?

        CustomValue.find_by(
          customized_id: customized.id, custom_field_id: custom_field.id
        )
      end

      def email_details
        details =  "From: " + @email[:from].formatted.first + "\n"
        details << "To:   " + @email[:to].formatted.join(', ') + "\n" if !@email.to.nil?
        details << "Cc:   " + @email[:cc].formatted.join(', ') + "\n" if !@email.cc.nil?
        details << "Date: " + @email[:date].to_s + "\n"
        "<pre>\n" + Mail::Encodings.unquote_and_convert_to(details, 'utf-8') + "</pre>\n\n"
      end

    end # module InstanceMethods
  end # module MailHandlerPatch
end # module RedmineHelpdesk

# Add module to MailHandler class
MailHandler.send(:include, ::RedmineHelpdesk::MailHandlerPatch)
