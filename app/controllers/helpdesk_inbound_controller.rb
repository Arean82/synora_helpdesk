class HelpdeskInboundController < ApplicationController
  MAX_INBOUND_EMAIL_BYTES = 10 * 1024 * 1024
  PUBLIC_SUBMISSION_LIMIT = 5
  PUBLIC_SUBMISSION_WINDOW = 10 * 60

  skip_before_action :verify_authenticity_token, only: [:receive]
  before_action :find_project_by_project_id, only: [:project_settings, :save_project_settings, :dashboard, :reports, :test_smtp, :contacts, :public_new, :public_create]
  before_action :authorize_unless_admin, only: [:project_settings, :save_project_settings, :dashboard, :reports, :test_smtp, :contacts]
  skip_before_action :check_if_login_required, only: [:receive, :public_new, :public_create, :csat, :public_status, :public_reply, :widget], raise: false

  accept_api_auth :receive, :escalate, :dashboard, :reports, :contacts, :project_settings, :save_project_settings, :ai_draft, :merge, :split_ticket

  # Instant inbound email webhook (Mailgun / SendGrid / Postmark / Postfix pipe)
  def receive
    secret = (Setting.plugin_synora_helpdesk || {})['webhook_secret'].to_s.strip
    if secret.present? && !valid_webhook_secret?(secret)
      render json: { error: 'Unauthorized webhook secret' }, status: :unauthorized
      return
    end

    if request.content_length.to_i > MAX_INBOUND_EMAIL_BYTES
      render json: { error: 'Email payload too large' }, status: :payload_too_large
      return
    end

    raw_email = params[:raw_email] || params[:body_mime] || request.raw_post
    if raw_email.blank?
      render json: { error: 'Empty email payload' }, status: :bad_request
      return
    end
    if raw_email.bytesize > MAX_INBOUND_EMAIL_BYTES
      render json: { error: 'Email payload too large' }, status: :payload_too_large
      return
    end

    # Route to project by recipient email if configured
    to_addr = params[:recipient].to_s.downcase.strip
    target_project = find_project_by_helpdesk_email(to_addr)
    if target_project.nil?
      Rails.logger.warn(
        "Helpdesk inbound email not routed: recipient #{to_addr.presence || '(blank)'}"
      )
      render json: { error: 'Recipient is not routed to a helpdesk project' }, status: :unprocessable_entity
      return
    end

    cfg = (Setting.plugin_synora_helpdesk || {})["project_#{target_project.id}"] || {}
    sender = params[:sender].to_s.strip
    sender = mail_from_header(raw_email) if sender.blank?
    if blocked_sender?(sender, cfg)
      render json: { error: 'Sender is blacklisted' }, status: :forbidden
      return
    end
    if blocked_attachment?(raw_email, cfg)
      render json: { error: 'Blocked attachment extension' }, status: :forbidden
      return
    end

    options = {
      unknown_user: 'accept',
      no_permission_check: '1',
      issue: { project: target_project.identifier }
    }

    if MailHandler.receive(raw_email, options)
      render json: { status: 'ok', routed_project: target_project.identifier }, status: :created
    else
      render json: { error: 'Failed to process email' }, status: :unprocessable_entity
    end
  rescue => e
    Rails.logger.error "Helpdesk inbound email failed: #{e.class}: #{e.message}"
    render json: { error: 'Failed to process email' }, status: :unprocessable_entity
  end

  # Escalate a helpdesk ticket into a developer task in another project
  def escalate
    return unless find_helpdesk_ticket
    ticket = @ticket

    target_project = Project.find_by(id: params[:target_project_id].to_i)
    if target_project.nil?
      render_404
      return
    end
    return unless authorize_issue_permission(:add_issues, target_project)

    tracker = target_project.trackers.first
    if !target_project.active? || tracker.nil?
      flash[:error] = "Project #{target_project.name} cannot receive escalated tickets."
      redirect_to issue_path(ticket)
      return
    end

    assigned_to_id = params[:assigned_to_id].to_i
    unless target_project.assignable_users.any? { |principal| principal.id == assigned_to_id }
      assigned_to_id = nil
    end

    dev_task = Issue.new(
      project: target_project,
      tracker: tracker,
      author: User.current,
      assigned_to_id: assigned_to_id,
      subject: "[Escalated ##{ticket.id}] #{ticket.subject}",
      description: "Escalated from Helpdesk Ticket ##{ticket.id} (#{ticket.project.name}):\n\n#{ticket.description}",
      is_private: true
    )
    created = false
    begin
      Issue.transaction do
        if dev_task.save
          IssueRelation.create!(issue_from: ticket, issue_to: dev_task, relation_type: IssueRelation::TYPE_RELATES)
          created = true
        else
          raise ActiveRecord::Rollback
        end
      end
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.error "Helpdesk escalation from ##{ticket.id} failed: #{e.class}: #{e.message}"
    end

    if created
      flash[:notice] = "Escalated to ##{dev_task.id} in #{target_project.name}"
    else
      flash[:error] = dev_task.errors.full_messages.presence&.join(', ') || 'Could not escalate the ticket.'
    end
    redirect_to issue_path(ticket)
  end

  # Public ticket view. Requires the signed token from the confirmation e-mail;
  # a ticket id alone is not enough to read a ticket any more.
  def public_status
    return if params[:token].blank?

    issue = RedmineHelpdesk::PublicToken.issue_for(params[:token])
    return if issue.nil?
    return if params[:ticket_id].present? && issue.id != params[:ticket_id].to_i

    @ticket = issue
  end

  def public_reply
    ticket = RedmineHelpdesk::PublicToken.issue_for(params[:token])
    if ticket.nil? || ticket.id != params[:ticket_id].to_i
      render plain: 'Invalid or expired ticket link.', status: :forbidden
      return
    end
    if params[:reply_text].present?
      ticket.init_journal(User.anonymous, "Customer Reply (#{params[:customer_email]}):\n\n#{params[:reply_text]}")
      ticket.save
      flash[:notice] = 'Reply added to ticket.'
    end
    redirect_to helpdesk_public_status_path(ticket_id: ticket.id, token: params[:token])
  end

  def widget
    @project = Project.find_by(identifier: params[:project_id].to_s) || Project.find_by(id: params[:project_id].to_i)
    cfg = @project ? ((Setting.plugin_synora_helpdesk || {})["project_#{@project.id}"] || {}) : {}
    if @project.nil? || cfg['enabled'] != '1'
      render plain: '// Helpdesk widget unavailable for this project',
             content_type: 'application/javascript', status: :not_found
      return
    end

    url = helpdesk_public_new_url(@project)
    render content_type: 'application/javascript', plain: <<~JS
      (function(){
        var btn = document.createElement('a');
        btn.href = #{url.to_json};
        btn.target = '_blank';
        btn.textContent = 'Support';
        btn.style.cssText = 'position:fixed;bottom:20px;right:20px;background:#2563eb;color:#fff;padding:10px 18px;border-radius:999px;font-family:sans-serif;font-size:14px;font-weight:600;text-decoration:none;box-shadow:0 4px 12px rgba(0,0,0,0.15);z-index:9999;';
        document.body.appendChild(btn);
      })();
    JS
  end

  def split_ticket
    source = Issue.find_by(id: params[:id].to_i)
    if source.nil? || !source.visible?
      render_404
      return
    end
    @project = source.project
    return unless authorize_issue_permission(:add_issues, source.project)

    new_issue = Issue.new(
      project: source.project,
      tracker: source.tracker,
      author: User.current,
      assigned_to: source.assigned_to,
      subject: params[:subject].presence || "Split from ##{source.id}: #{source.subject}",
      description: params[:notes].presence || source.description
    )
    if new_issue.save
      IssueRelation.create(issue_from: source, issue_to: new_issue, relation_type: IssueRelation::TYPE_RELATES)
      flash[:notice] = "Split into new Ticket ##{new_issue.id}"
      redirect_to issue_path(new_issue)
    else
      flash[:error] = new_issue.errors.full_messages.join(', ')
      redirect_to issue_path(source)
    end
  end

  def ai_draft
    issue = Issue.find_by(id: params[:id].to_i)
    if issue.nil? || !issue.visible?
      render_404
      return
    end
    @project = issue.project
    return unless authorize_issue_permission(:view_issues, issue.project)

    hook_res = Redmine::Hook.call_hook(:helpdesk_ai_draft, issue: issue, user: User.current).reject(&:blank?)
    draft = hook_res.first.presence
    draft ||= "Hello,\n\nThank you for reaching out regarding \"#{issue.subject}\" (Ticket ##{issue.id}). Our team is reviewing your request and will provide an update shortly.\n\nBest regards,\n#{User.current.name}"
    render json: { draft: draft, ai_plugin_detected: hook_res.any? }
  end

  def gdpr_anonymize
    ticket = Issue.find_by(id: params[:id].to_i)
    if ticket.nil? || !ticket.visible?
      render_404
      return
    end
    @project = ticket.project
    return unless authorize_issue_permission(:edit_issues, ticket.project)

    changed = redact_issue_pii(ticket)
    if changed
      ticket.init_journal(User.current, 'GDPR: Customer PII anonymized.')
      ticket.save
      flash[:notice] = "Ticket ##{ticket.id} anonymized."
    else
      flash[:warning] = "No customer PII found on Ticket ##{ticket.id}."
    end
    redirect_to issue_path(ticket)
  end

  def test_smtp
    cfg = (Setting.plugin_synora_helpdesk || {})["project_#{@project.id}"] || {}
    host = cfg['smtp_address'].to_s.strip
    if host.blank?
      flash[:error] = 'SMTP Host is blank.'
    elsif !RedmineHelpdesk::HostValidator.allowed?(host)
      flash[:error] =
        "SMTP host #{host} resolves to a private address. Add it to the SMTP host allowlist to test it."
    else
      result = RedmineHelpdesk::SmtpTester.new(cfg).run
      flash[result[:ok] ? :notice : :error] = result[:message]
    end
    redirect_to project_helpdesk_settings_path(@project)
  end

  # Customer directory: the owner-email custom field is authoritative, the
  # "From:" header line of older tickets is used as a fallback.
  def contacts
    emails = []

    owner_field = CustomField.find_by(name: 'owner-email')
    if owner_field
      stored = CustomValue.where(
        customized_type: 'Issue',
        custom_field_id: owner_field.id,
        customized_id: @project.issues.select(:id)
      ).where.not(value: nil).where.not(value: '')
      emails.concat(stored.distinct.pluck(:value))
    end

    @project.issues.order(created_on: :desc).limit(100).each do |issue|
      line = issue.description.to_s.lines.first.to_s.strip
      next unless line.start_with?('From:')

      emails << line.sub('From:', '').strip
    end

    @contacts = emails.map(&:strip).
                select { |email| RedmineHelpdesk::EmailRedactor.valid_address?(email) }.
                uniq.sort
  end

  def reports
    @cfg = (Setting.plugin_synora_helpdesk || {})["project_#{@project.id}"] || {}
    @issues = @project.issues.includes(:status, :priority, :assigned_to)
    @total_tickets = @issues.count
    open_issues = @project.issues.open
    @open_count = open_issues.count
    @closed_count = @total_tickets - @open_count
    res_hours = RedmineHelpdesk::Sla.resolution_hours(@project)
    @breached_count = open_issues.where(created_on: ...res_hours.hours.ago).count
    @by_status = @issues.group_by(&:status).transform_values(&:size)
    @by_priority = @issues.group_by(&:priority).transform_values(&:size)
    @by_assignee = @issues.select(&:assigned_to).group_by(&:assigned_to).transform_values(&:size)
    @avg_first_response_hours = average_first_response_hours(@issues)

    respond_to do |format|
      format.html
      format.json do
        render json: {
          project_id: @project.id,
          open: @open_count,
          closed: @closed_count,
          breached: @breached_count,
          avg_first_response_hours: @avg_first_response_hours
        }
      end
      format.csv do
        send_data helpdesk_report_csv(@issues),
                  filename: "helpdesk-report-#{@project.identifier}.csv",
                  type: 'text/csv'
      end
    end
  end

  # Records the customer satisfaction rating for a ticket.
  # Ratings are stored in the plugin settings hash under "csat_<issue_id>".
  def csat
    issue = Issue.find_by(id: params[:id].to_i)
    if issue.nil?
      render plain: 'Ticket not found', status: :not_found
      return
    end
    rating = params[:rating].to_s
    unless HelpdeskCsatRating::RATINGS.include?(rating)
      render plain: 'Invalid rating', status: :bad_request
      return
    end
    entry = HelpdeskCsatRating.record(issue, rating)
    if entry && entry.persisted?
      render plain: "Thank you for your feedback (#{rating}) on Ticket ##{issue.id}."
    else
      render plain: 'Invalid rating', status: :bad_request
    end
  end

  def public_new
    @helpdesk_config = (Setting.plugin_synora_helpdesk || {})["project_#{@project.id}"] || {}
    render_404 unless helpdesk_enabled?(@project)
  end

  def public_create
    return render_404 unless helpdesk_enabled?(@project)

    cfg = (Setting.plugin_synora_helpdesk || {})["project_#{@project.id}"] || {}
    customer_email = params[:customer_email].to_s.strip

    unless RedmineHelpdesk::EmailRedactor.valid_address?(customer_email)
      flash[:error] = 'Please enter a valid e-mail address.'
      redirect_to helpdesk_public_new_path(@project)
      return
    end
    if blocked_sender?(customer_email, cfg)
      flash[:error] = 'This e-mail domain is not allowed.'
      redirect_to helpdesk_public_new_path(@project)
      return
    end
    unless public_submission_allowed?
      flash[:error] = 'Too many tickets submitted from your network. Please try again later.'
      redirect_to helpdesk_public_new_path(@project)
      return
    end

    issue = Issue.new(
      project: @project,
      tracker: @project.trackers.first,
      author: User.anonymous,
      subject: params[:subject].to_s.strip,
      description: "From: #{customer_email}\n\n#{params[:description]}"
    )
    if auto_priority?(issue.subject, @project)
      issue.priority = highest_priority
    end
    if issue.save
      token = RedmineHelpdesk::PublicToken.generate(issue)
      status_url = helpdesk_public_status_url(ticket_id: issue.id, token: token)
      if cfg['auto_reply_enabled'] == '1'
        first_reply_cf = CustomField.find_by(name: 'helpdesk-first-reply')
        reply_msg = first_reply_cf ? @project.custom_value_for(first_reply_cf)&.value : nil
        reply_msg = "Thank you for contacting support. Your ticket ##{issue.id} has been received." if reply_msg.blank?
        reply_msg = "#{reply_msg}\n\nTrack your ticket: #{status_url}"
        issue.init_journal(User.anonymous, reply_msg)
        issue.save
        # The subject is fixed so the public form cannot be used to send an
        # arbitrary subject line to an arbitrary address.
        reply_params = {
          recipient: customer_email,
          text: reply_msg,
          subject: "Ticket ##{issue.id} received"
        }
        begin
          HelpdeskMailer.email_to_supportclient(issue, reply_params).deliver_later
        rescue
          HelpdeskMailer.email_to_supportclient(issue, reply_params).deliver_now rescue nil
        end
      end
      flash[:notice] = "Ticket ##{issue.id} submitted successfully."
      redirect_to helpdesk_public_status_path(ticket_id: issue.id, token: token)
    else
      flash[:error] = issue.errors.full_messages.join(', ')
      redirect_to helpdesk_public_new_path(@project)
    end
  end

  def dashboard
    @cfg = (Setting.plugin_synora_helpdesk || {})["project_#{@project.id}"] || {}
    res_hours = RedmineHelpdesk::Sla.resolution_hours(@project)
    @res_hours = res_hours
    open_scope = @project.issues.open
    breached_scope = open_scope.where(created_on: ...res_hours.hours.ago)

    @open_count = open_scope.count
    @unassigned_count = open_scope.where(assigned_to_id: nil).count
    @my_count = open_scope.where(assigned_to_id: User.current.id).count
    @sla_breached_count = breached_scope.count

    @open_tickets = open_scope.order(updated_on: :desc).limit(50)
    @unassigned_tickets = open_scope.where(assigned_to_id: nil).order(updated_on: :desc).limit(10)
    @my_tickets = open_scope.where(assigned_to_id: User.current.id).order(updated_on: :desc).limit(10)
    @sla_breached = breached_scope.order(created_on: :asc).limit(10)
  end

  def merge
    source = Issue.find_by(id: params[:id].to_i)
    target = Issue.find_by(id: params[:target_issue_id].to_i)
    if source.nil? || target.nil? || !source.visible? || !target.visible?
      render_404
      return
    end
    if source.id == target.id
      flash[:error] = 'Cannot merge a ticket into itself.'
      redirect_to issue_path(source)
      return
    end
    return unless authorize_issue_permission(:edit_issues, source.project)
    return unless authorize_issue_permission(:edit_issues, target.project)

    @project = target.project
    merged = false
    begin
      Issue.transaction do
        source.journals.update_all(journalized_id: target.id)
        source.attachments.update_all(container_id: target.id, container_type: 'Issue')
        move_watchers(source, target)
        move_relations(source, target)
        TimeEntry.where(issue_id: source.id).update_all(
          issue_id: target.id, project_id: target.project_id
        )
        target.init_journal(User.current, "Merged ticket ##{source.id} (#{source.subject}) into this ticket.")
        target.save!
        closed_status = IssueStatus.where(is_closed: true).first
        source.status = closed_status if closed_status
        source.save!
        merged = true
      end
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.error(
        "Helpdesk merge ##{source.id} into ##{target.id} failed: #{e.class}: #{e.message}"
      )
    end

    if merged
      flash[:notice] = "Merged ##{source.id} into ##{target.id}"
      redirect_to issue_path(target)
    else
      flash[:error] = "Could not merge ##{source.id} into ##{target.id}."
      redirect_to issue_path(source)
    end
  end

  def project_settings
    @helpdesk_config = (Setting.plugin_synora_helpdesk || {})["project_#{@project.id}"] || {}
  end

  def save_project_settings
    s = Setting.plugin_synora_helpdesk || {}
    existing = s["project_#{@project.id}"] || {}
    s["project_#{@project.id}"] = {
      'enabled' => params[:enabled] == '1' ? '1' : '0',
      'sender_email' => params[:sender_email].to_s.strip,
      'reply_to' => params[:reply_to].to_s.strip,
      'smtp_address' => params[:smtp_address].to_s.strip,
      'smtp_port' => params[:smtp_port].present? ? params[:smtp_port].to_i : 587,
      'smtp_username' => params[:smtp_username].to_s.strip,
      'smtp_password' => secret_value(existing, 'smtp_password', params[:smtp_password], params[:clear_smtp_password]),
      'smtp_tls' => params[:smtp_tls] == '1' ? '1' : '0',
      'smtp_encryption' => params[:smtp_encryption].to_s.strip.presence || 'auto',
      'smtp_authentication' => params[:smtp_authentication].to_s.strip.presence || 'login',
      'smtp_verify_ssl' => params[:smtp_verify_ssl] == '0' ? '0' : '1',
      'smtp_domain' => params[:smtp_domain].to_s.strip,
      'imap_host' => params[:imap_host].to_s.strip,
      'imap_port' => params[:imap_port].present? ? params[:imap_port].to_i : 993,
      'imap_username' => params[:imap_username].to_s.strip,
      'imap_password' => secret_value(existing, 'imap_password', params[:imap_password], params[:clear_imap_password]),
      'blacklist_domains' => params[:blacklist_domains].to_s.strip,
      'attachment_blacklist' => params[:attachment_blacklist].to_s.strip,
      'auto_priority_keywords' => params[:auto_priority_keywords].to_s.strip,
      'auto_reply_enabled' => params[:auto_reply_enabled] == '1' ? '1' : '0',
      'sla_first_response_hours' => params[:sla_first_response_hours].to_i,
      'sla_resolution_hours' => params[:sla_resolution_hours].to_i,
      'canned_responses' => params[:canned_responses].to_s
    }
    Setting.plugin_synora_helpdesk = s
    flash[:notice] = l(:notice_successful_update)
    redirect_to project_helpdesk_settings_path(@project)
  end

  private

  def helpdesk_enabled?(project)
    config = (Setting.plugin_synora_helpdesk || {})["project_#{project.id}"] || {}
    config['enabled'] == '1'
  end

  # Simple per-IP throttle for the anonymous ticket form. Uses the Rails cache,
  # so it is shared across workers when a shared cache store is configured.
  def public_submission_allowed?
    key = "helpdesk:public:#{request.remote_ip}"
    now = Time.zone.now.to_i
    stamps = Array(Rails.cache.read(key)).select do |stamp|
      stamp.to_i > now - PUBLIC_SUBMISSION_WINDOW
    end
    return false if stamps.size >= PUBLIC_SUBMISSION_LIMIT

    stamps << now
    Rails.cache.write(key, stamps, expires_in: PUBLIC_SUBMISSION_WINDOW)
    true
  end

  # Keeps the stored secret when the field is left blank, encrypts a new one,
  # and clears it when the "remove" checkbox is ticked.
  def secret_value(existing, key, submitted, clear)
    return '' if clear == '1'

    value = submitted.to_s
    return existing[key].to_s if value.blank?

    RedmineHelpdesk::Secret.encrypt(value)
  end

  def move_watchers(source, target)
    Watcher.where(watchable_type: 'Issue', watchable_id: source.id).find_each do |watcher|
      next if Watcher.where(watchable_type: 'Issue', watchable_id: target.id, user_id: watcher.user_id).exists?

      Watcher.create(watchable: target, user_id: watcher.user_id)
    end
  end

  def move_relations(source, target)
    IssueRelation.where(issue_from_id: source.id).find_each do |relation|
      next if relation.issue_to_id == target.id

      relation.issue_from_id = target.id
      relation.save
    end
    IssueRelation.where(issue_to_id: source.id).find_each do |relation|
      next if relation.issue_from_id == target.id

      relation.issue_to_id = target.id
      relation.save
    end
  end

  # Returns the From address of the raw message (used when the webhook does not
  # send a separate sender parameter).
  def mail_from_header(raw_email)
    Mail.new(raw_email).from.to_a.first.to_s
  rescue StandardError
    ''
  end

  def sender_domain(value)
    text = value.to_s.strip.downcase
    at = text.rindex('@')
    return nil if at.nil?

    domain = text[(at + 1)..].to_s.split('>').first.to_s.strip
    domain = domain[0..-2] while domain.end_with?('.')
    domain.presence
  end

  def blocked_sender?(sender, config)
    blocked = config['blacklist_domains'].to_s.split(',').map { |entry| entry.strip.downcase }.reject(&:blank?)
    return false if blocked.empty?

    domain = sender_domain(sender)
    return false if domain.nil?

    blocked.any? { |entry| domain == entry || domain.end_with?(".#{entry}") }
  end

  def blocked_attachment?(raw_email, config)
    blocked = config['attachment_blacklist'].to_s.split(',').map { |entry| entry.strip.downcase }.reject(&:blank?)
    return false if blocked.empty?

    extensions = blocked.map { |entry| entry.start_with?('.') ? entry : ".#{entry}" }
    Mail.new(raw_email).attachments.any? do |attachment|
      filename = attachment.filename.to_s.downcase
      extensions.any? { |extension| filename.end_with?(extension) }
    end
  rescue StandardError
    false
  end

  def auto_priority_keywords(project)
    configured = RedmineHelpdesk::Sla.project_config(project)['auto_priority_keywords'].
      to_s.split(',').map { |keyword| keyword.strip.downcase }.reject(&:blank?)
    configured.empty? ? %w[urgent down outage] : configured
  end

  def auto_priority?(subject, project)
    text = subject.to_s.downcase
    auto_priority_keywords(project).any? { |keyword| text.include?(keyword) }
  end

  def highest_priority
    IssuePriority.active.order(position: :desc).first
  end

  # Compares the webhook secret in constant time and without leaking its length.
  def valid_webhook_secret?(secret)
    provided = request.headers['X-Helpdesk-Secret'].to_s
    provided = params[:secret].to_s if provided.blank?
    return false if provided.empty?

    ActiveSupport::SecurityUtils.secure_compare(
      ::Digest::SHA256.hexdigest(provided),
      ::Digest::SHA256.hexdigest(secret)
    )
  end

  # Average hours until the first agent note on the given issues.
  # Returns nil when no agent has answered yet.
  def average_first_response_hours(issues)
    issue_list = issues.to_a
    return nil if issue_list.empty?

    issues_by_id = issue_list.index_by(&:id)
    journals = Journal.where(journalized_type: 'Issue', journalized_id: issues_by_id.keys).
               where.not(notes: nil).
               where.not(notes: '').
               order(:created_on)
    first_notes = {}
    journals.each do |journal|
      next if journal.private_notes?

      issue = issues_by_id[journal.journalized_id]
      next if issue.nil? || journal.user_id == issue.author_id

      first_notes[journal.journalized_id] ||= journal
    end
    samples = first_notes.values.map do |journal|
      (journal.created_on - issues_by_id[journal.journalized_id].created_on) / 3600.0
    end
    return nil if samples.empty?

    (samples.sum / samples.size).round(1)
  end

  def helpdesk_report_csv(issues)
    require 'csv'
    CSV.generate(headers: true) do |csv|
      csv << ['ID', 'Subject', 'Status', 'Priority', 'Assignee', 'Created On']
      issues.each do |issue|
        csv << [issue.id, issue.subject, issue.status&.name, issue.priority&.name,
                issue.assigned_to&.name, issue.created_on.strftime('%Y-%m-%d %H:%M')]
      end
    end
  end

  # Redacts e-mail addresses from the ticket description, every journal note and
  # the customer custom fields. Returns true when something changed.
  def redact_issue_pii(ticket)
    changed = false

    if ticket.description.present?
      redacted = RedmineHelpdesk::EmailRedactor.redact(ticket.description)
      if redacted != ticket.description
        ticket.description = redacted
        changed = true
      end
    end

    ticket.journals.each do |journal|
      next if journal.notes.blank?

      redacted = RedmineHelpdesk::EmailRedactor.redact(journal.notes)
      next if redacted == journal.notes

      # update_column skips validations and callbacks: no notifications are sent
      journal.update_column(:notes, redacted)
      changed = true
    end

    copy_to = custom_value_for(ticket, 'copy-to')
    if copy_to && copy_to.value.present?
      redacted = RedmineHelpdesk::EmailRedactor.redact(copy_to.value)
      if redacted != copy_to.value
        copy_to.update_column(:value, redacted)
        changed = true
      end
    end

    owner_email = custom_value_for(ticket, 'owner-email')
    if owner_email && owner_email.value.present?
      owner_email.update_column(:value, '')
      changed = true
    end

    changed
  end

  def custom_value_for(customized, name)
    field = CustomField.find_by(name: name)
    return nil if field.nil?

    customized.custom_value_for(field)
  end

  # Loads the ticket referenced by params[:id] and exposes it as @ticket.
  # Returns false (and renders 404) when it does not exist or is not visible
  # to the current user, so every helpdesk action shares the same IDOR guard.
  def find_helpdesk_ticket
    @ticket = Issue.find_by(id: params[:id].to_i)
    if @ticket.nil? || !@ticket.visible?
      render_404
      return false
    end
    @project = @ticket.project
    true
  end

  # Authorizes a Redmine issue permission on the given project and renders the
  # standard denial response (403 / login) when it is missing.
  def authorize_issue_permission(permission, project)
    return true if User.current.allowed_to?(permission, project)
    deny_access
    false
  end

  def authorize_unless_admin
    return true if User.current.admin?
    authorize
  end

  def find_project_by_helpdesk_email(email)
    return nil if email.blank?
    settings = Setting.plugin_synora_helpdesk || {}
    settings.each do |key, val|
      next unless key.start_with?('project_') && val.is_a?(Hash)
      if val['enabled'] == '1' && val['sender_email'].to_s.downcase.strip == email
        proj_id = key.sub('project_', '').to_i
        return Project.find_by(id: proj_id)
      end
    end
    nil
  end
end
