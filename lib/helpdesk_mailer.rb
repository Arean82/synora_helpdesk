#
# With Rails 3 mail is send with the mail method. Sadly redmine
# uses this method-name too in their mailer. This is the reason
# why we need our own Mailer class.
#
class HelpdeskMailer < ActionMailer::Base
  helper :application
  helper :issues

  include Redmine::I18n
  include MacroExpander

  # set the hostname for url_for helper
  def self.default_url_options
    { :host => Setting.host_name, :protocol => Setting.protocol }
  end

  # Sending email notifications to the supportclient
  def email_to_supportclient(issue, params)
    # issue, recipient, journal=nil, text='', copy_to=nil

    recipient = params[:recipient]
    journal = params[:journal]
    text = params[:text]
    carbon_copy = params[:carbon_copy]

    redmine_headers 'Project' => issue.project.identifier,
                    'Issue-Id' => issue.id,
                    'Issue-Author' => issue.author.login
    redmine_headers 'Issue-Assignee' => issue.assigned_to.login if issue.assigned_to
    message_id issue
    references issue

    subject = params[:subject].presence || "[#{issue.project.name} - ##{issue.id}] #{issue.subject}"
    # Set 'from' email-address to 'helpdesk-sender-email' if available.
    # Falls back to regular redmine behaviour if 'sender' is empty.
    p = issue.project
    cfg = p.present? ? ((Setting.plugin_redmine_helpdesk || {})["project_#{p.id}"] || {}) : {}
    s = CustomField.find_by_name('helpdesk-sender-email')
    sender = p.custom_value_for(s).try(:value) if p.present? && s.present?
    sender = cfg['sender_email'].presence if sender.blank? && cfg['enabled'] == '1'
    sender = sender.gsub('##user-name##', User.current.name) if sender.present?
    from_address = sender.presence || Setting.mail_from
    configured_reply_to = cfg['enabled'] == '1' ? cfg['reply_to'].presence : nil
    reply_to_address = configured_reply_to || from_address
    # If a custom field with text for the first reply is
    # available then use this one instead of the regular
    r = CustomField.find_by_name('helpdesk-first-reply')
    f = CustomField.find_by_name('helpdesk-email-footer')
    reply  = p.nil? || r.nil? ? '' : p.custom_value_for(r).try(:value)
    footer = p.nil? || f.nil? ? '' : p.custom_value_for(f).try(:value)
    # add carbon copy
    ct = CustomField.find_by_name('copy-to')
    if carbon_copy.nil?
      carbon_copy = issue.custom_value_for(ct).try(:value)
    end
    # add any attachements
    if journal.present? && text.present?
      journal.details.each do |d|
        if d.property == 'attachment'
          a = Attachment.find(d.prop_key)
          begin
            attachments[a.filename] = File.binread(a.diskfile)
          rescue
            # ignore rescue
          end
        end
      end
    end
    if @message_id_object
      headers[:message_id] = "<#{self.class.message_id_for(@message_id_object)}>"
    end
    if @references_objects
      headers[:references] = @references_objects.collect {|o| "<#{self.class.references_for(o)}>"}.join(' ')
    end
    # create mail object to deliver
    mail = if text.present? || reply.present?
      # sending out the journal note to the support client
      # or the first reply message
      t = text.present? ? "#{text}\n\n#{footer}" : reply
      body = expand_macros(t, issue, journal)

      # precess reply-separator
      f = CustomField.find_by_name('helpdesk-reply-separator')
      reply_separator = issue.project.custom_value_for(f).try(:value)
      if !reply_separator.blank?
        body = reply_separator + "\n\n" + body
      end

      mail_opts = {
        :from     => from_address,
        :reply_to => reply_to_address,
        :to       => recipient,
        :subject  => subject,
        :body     => body,
        :date     => Time.zone.now,
        :cc       => carbon_copy
      }
      if cfg['enabled'] == '1' && cfg['smtp_address'].present?
        mail_opts[:delivery_method_options] = {
          address: cfg['smtp_address'],
          port: (cfg['smtp_port'] || 587).to_i,
          user_name: cfg['smtp_username'].presence,
          password: RedmineHelpdesk::Secret.decrypt(cfg['smtp_password']).presence,
          enable_starttls_auto: cfg['smtp_tls'] != '0'
        }.compact
      end
      mail(mail_opts)
    else
      # fallback to a regular notification email rendered with Redmine's views.
      # A new ticket has no journal yet, so issue_add is used in that case.
      @issue = issue
      @journal = journal
      @user = User.current
      @issue_url = url_for(:controller => 'issues', :action => 'show', :id => issue)
      template_name = 'issue_add'
      if journal.present?
        template_name = 'issue_edit'
        @journal_details = journal.visible_details
      end
      mail(
        :from     => from_address,
        :reply_to => reply_to_address,
        :to       => recipient,
        :subject  => subject,
        :date     => Time.zone.now,
        :template_path => 'mailer',
        :template_name => template_name,
        :cc            => carbon_copy
      )
    end
    # return mail object to deliver it
    return mail
  end

  private

  # Appends a Redmine header field (name is prepended with 'X-Redmine-')
  def redmine_headers(h)
    h.each { |k,v| headers["X-Redmine-#{k}"] = v.to_s }
  end

  def self.token_for(object, rand=true)
    timestamp = object.send(object.respond_to?(:created_on) ? :created_on : :updated_on)
    hash = [
      "redmine",
      "#{object.class.name.demodulize.underscore}-#{object.id}",
      timestamp.strftime("%Y%m%d%H%M%S")
    ]
    if rand
      hash << Redmine::Utils.random_hex(8)
    end
    # Extract the domain from Setting.mail_from without regular expressions:
    # "Redmine <redmine@example.com>" and "redmine@example.com>" both yield
    # "example.com".
    mail_from = Setting.mail_from.to_s.strip
    at = mail_from.rindex('@')
    host = at ? mail_from[(at + 1)..].to_s : mail_from
    host = host.split('>').first.to_s.strip
    host = "#{::Socket.gethostname}.redmine" if host.empty?
    "#{hash.join('.')}@#{host}"
  end

  # Returns a Message-Id for the given object
  def self.message_id_for(object)
    token_for(object, true)
  end

  # Returns a uniq token for a given object referenced by all notifications
  # related to this object
  def self.references_for(object)
    token_for(object, false)
  end

  def message_id(object)
    @message_id_object = object
  end

  def references(object)
    @references_objects ||= []
    @references_objects << object
  end
end
