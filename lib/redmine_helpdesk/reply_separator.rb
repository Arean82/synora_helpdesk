module RedmineHelpdesk
  # Cuts everything from the configured reply separator onwards, so the quoted
  # history of an inbound e-mail is not repeated back to the customer.
  #
  # Implemented with plain string operations (no regular expressions) because
  # the separator is administrator-configured text.
  module ReplySeparator
    def self.strip(text, separator)
      return text if text.nil?

      marker = separator.to_s
      return text if marker.empty?

      index = text.index(marker)
      return text if index.nil?

      text[0...index].rstrip
    end
  end
end
