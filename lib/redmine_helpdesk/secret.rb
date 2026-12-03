module RedmineHelpdesk
  # Encrypts SMTP/IMAP passwords with Redmine's cipher.
  #
  # When config/configuration.yml defines database_cipher_key the stored value
  # is AES encrypted; otherwise Redmine returns the text unchanged, so the
  # plugin keeps working on installations without a cipher key. Values written
  # before this change are plain text and are returned as-is.
  module Secret
    class << self
      def encrypt(value)
        return value if value.nil?

        Redmine::Ciphering.encrypt_text(value)
      end

      def decrypt(value)
        return value if value.blank?

        Redmine::Ciphering.decrypt_text(value)
      end
    end
  end
end
