require 'net/smtp'
require 'openssl'

module RedmineHelpdesk
  # Performs a real SMTP handshake for the "Test SMTP Connection" button.
  # Supports all standard protocols (auto STARTTLS, required STARTTLS,
  # implicit SSL/TLS, and plain) and auth methods (login, plain, cram_md5, none),
  # with optional SSL certificate verification and custom HELO/EHLO domain.
  class SmtpTester
    TIMEOUT = 5
    SUPPORTED_AUTH = %w[login plain cram_md5 xoauth2 none].freeze

    def initialize(config)
      @host = config['smtp_address'].to_s.strip
      @port = (config['smtp_port'] || 587).to_i
      @username = config['smtp_username'].to_s
      @password = RedmineHelpdesk::Secret.decrypt(config['smtp_password']).to_s
      @tls = config['smtp_tls'] != '0'
      @encryption = config['smtp_encryption'].to_s.strip.downcase
      @encryption = default_encryption if @encryption.empty?
      @auth_method = config['smtp_authentication'].to_s.strip.downcase
      @verify_ssl = config['smtp_verify_ssl'] != '0'
      @domain = config['smtp_domain'].to_s.strip
    end

    def run
      smtp = Net::SMTP.new(@host, @port)
      smtp.open_timeout = TIMEOUT
      smtp.read_timeout = TIMEOUT

      configure_encryption(smtp)

      smtp.start(helo_domain, *authentication) { |_connection| }
      { ok: true, message: "SMTP connection to #{@host}:#{@port} (#{@encryption}) succeeded!" }
    rescue => e
      { ok: false, message: "SMTP connection failed: #{e.message}" }
    end

    private

    def default_encryption
      return 'ssl' if @port == 465

      @tls ? 'auto' : 'none'
    end

    def ssl_context
      ctx = OpenSSL::SSL::SSLContext.new
      ctx.verify_mode = @verify_ssl ? OpenSSL::SSL::VERIFY_PEER : OpenSSL::SSL::VERIFY_NONE
      ctx
    end

    def configure_encryption(smtp)
      case @encryption
      when 'ssl', 'tls'
        smtp.enable_tls(ssl_context)
      when 'starttls'
        smtp.enable_starttls(ssl_context)
      when 'auto'
        if @port == 465
          smtp.enable_tls(ssl_context)
        else
          smtp.enable_starttls_auto(ssl_context)
        end
      when 'none'
        smtp.disable_starttls if smtp.respond_to?(:disable_starttls)
        smtp.disable_tls if smtp.respond_to?(:disable_tls)
      else
        smtp.enable_starttls_auto(ssl_context)
      end
    end

    def authentication
      return [] if @username.empty? || @auth_method == 'none'

      method = SUPPORTED_AUTH.include?(@auth_method) ? @auth_method.to_sym : :login
      [@username, @password, method]
    end

    def helo_domain
      return @domain unless @domain.empty?

      host_name = Setting.host_name.to_s.strip
      host_name.empty? ? 'localhost' : host_name
    end
  end
end
