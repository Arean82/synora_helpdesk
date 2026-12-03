require 'net/smtp'
require 'openssl'

module RedmineHelpdesk
  # Performs a real SMTP handshake for the "Test SMTP Connection" button:
  # implicit TLS on 465, STARTTLS when enabled, authentication when a username
  # is configured, and hard timeouts so a dead server cannot hang a worker.
  class SmtpTester
    TIMEOUT = 5

    def initialize(config)
      @host = config['smtp_address'].to_s.strip
      @port = (config['smtp_port'] || 587).to_i
      @username = config['smtp_username'].to_s
      @password = RedmineHelpdesk::Secret.decrypt(config['smtp_password']).to_s
      @tls = config['smtp_tls'] != '0'
    end

    def run
      smtp = Net::SMTP.new(@host, @port)
      smtp.open_timeout = TIMEOUT
      smtp.read_timeout = TIMEOUT

      if @port == 465
        smtp.enable_tls(OpenSSL::SSL::VERIFY_PEER)
      elsif @tls
        smtp.enable_starttls_auto
      end

      smtp.start(helo_domain, *authentication) { |_connection| }
      { ok: true, message: "SMTP connection to #{@host}:#{@port} succeeded!" }
    rescue => e
      { ok: false, message: "SMTP connection failed: #{e.message}" }
    end

    private

    def authentication
      return [] if @username.empty?

      [@username, @password, :login]
    end

    def helo_domain
      host_name = Setting.host_name.to_s.strip
      host_name.empty? ? 'localhost' : host_name
    end
  end
end
