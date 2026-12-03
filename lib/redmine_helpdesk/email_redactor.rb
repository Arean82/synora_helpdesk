module RedmineHelpdesk
  # Deterministic e-mail address redaction used by the GDPR action.
  #
  # Deliberately implemented without regular expressions: the input is scanned
  # character by character so the result is predictable for any text.
  module EmailRedactor
    REPLACEMENT = '[REDACTED_EMAIL]'.freeze

    LOCAL_CHARS = ('a'..'z').to_a + ('A'..'Z').to_a + ('0'..'9').to_a + %w[. _ % + -]
    DOMAIN_CHARS = ('a'..'z').to_a + ('A'..'Z').to_a + ('0'..'9').to_a + %w[. -]
    LETTERS = ('a'..'z').to_a + ('A'..'Z').to_a

    class << self
      # Returns +text+ with every e-mail address replaced by REPLACEMENT.
      def redact(text)
        source = text.to_s
        return source if source.empty?

        result = +''
        index = 0
        while index < source.length
          if address_start?(source, index)
            finish = address_end(source, index)
            if finish
              result << REPLACEMENT
              index = finish
              next
            end
          end
          result << source[index]
          index += 1
        end
        result
      end

      # Returns true when +value+ is a single, plain e-mail address.
      def valid_address?(value)
        text = value.to_s.strip
        return false if text.empty?

        at = text.rindex('@')
        return false if at.nil? || at.zero? || at == text.length - 1

        local = text[0...at]
        return false if local.start_with?('.') || local.end_with?('.')
        return false unless local.chars.all? { |char| LOCAL_CHARS.include?(char) }

        domain = text[(at + 1)..].to_s
        return false if domain.start_with?('.') || domain.start_with?('-') || domain.end_with?('.')
        return false unless domain.chars.all? { |char| DOMAIN_CHARS.include?(char) }

        dot = domain.rindex('.')
        return false if dot.nil?

        tld = domain[(dot + 1)..].to_s
        tld.length >= 2 && tld.chars.all? { |char| LETTERS.include?(char) }
      end

      private

      # A candidate address must not start in the middle of a word or of a
      # longer address.
      def address_start?(source, index)
        char = source[index]
        return false unless LOCAL_CHARS.include?(char)
        return true if index.zero?

        previous = source[index - 1]
        !LOCAL_CHARS.include?(previous) && previous != '@'
      end

      # Returns the index just past the address that starts at +start+, or nil
      # when the characters there do not form a valid address.
      def address_end(source, start)
        at = start
        at += 1 while at < source.length && LOCAL_CHARS.include?(source[at])
        return nil unless at < source.length && source[at] == '@'

        local = source[start...at]
        return nil if local.empty? || local.end_with?('.')

        index = at + 1
        domain_start = index
        index += 1 while index < source.length && DOMAIN_CHARS.include?(source[index])
        # a trailing dot belongs to the surrounding sentence, not to the domain
        index -= 1 while index > domain_start && source[index - 1] == '.'

        domain = source[domain_start...index]
        return nil if domain.empty?
        return nil if domain.start_with?('.') || domain.start_with?('-')

        dot = domain.rindex('.')
        return nil if dot.nil?

        tld = domain[(dot + 1)..]
        return nil if tld.length < 2
        return nil unless tld.chars.all? { |char| LETTERS.include?(char) }

        index
      end
    end
  end
end
