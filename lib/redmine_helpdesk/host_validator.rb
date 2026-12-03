require 'ipaddr'
require 'resolv'

module RedmineHelpdesk
  # Guards outbound connections against SSRF. Hostnames that resolve to
  # loopback, private, link-local or otherwise reserved ranges are rejected
  # unless an administrator explicitly allowlists the host.
  module HostValidator
    PRIVATE_RANGES = %w[
      0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16
      172.16.0.0/12 192.0.0.0/24 192.168.0.0/16 198.18.0.0/15
      ::/128 ::1/128 ::ffff:0:0/96 fc00::/7 fe80::/10
    ].map { |range| IPAddr.new(range) }.freeze

    class << self
      def allowed?(host)
        name = host.to_s.strip
        return false if name.empty?
        return true if allowlisted?(name)

        addresses = Resolv.getaddresses(name)
        return false if addresses.empty?

        addresses.none? { |address| private_address?(address) }
      rescue StandardError
        false
      end

      def private_address?(address)
        ip = IPAddr.new(address)
        PRIVATE_RANGES.any? { |range| range.include?(ip) }
      rescue StandardError
        true
      end

      def allowlisted?(host)
        name = host.to_s.strip.downcase
        entries.any? { |entry| entry == name }
      end

      private

      def entries
        (Setting.plugin_redmine_helpdesk || {})['smtp_host_allowlist'].
          to_s.split(',').map { |entry| entry.strip.downcase }.reject(&:blank?)
      end
    end
  end
end
