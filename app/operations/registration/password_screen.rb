require "zlib"

module Registration
  module PasswordScreen
    # Compare whole candidates locally. Never transform the bytes used for hashing.
    COMMON = Zlib::GzipReader.open(Rails.root.join("vendor/django/common-passwords.txt.gz")) do |file|
      file.each_line.to_set(&:chomp).merge(%w[
        123456789012345 1234567890123456 123456789012345678 1234567890123456789
        password1234567 password12345678 password123456789 password1234567890
        qwertyuiopasdfg qwertyuiopasdfgh qwertyuiopasdfghjkl qwertyuiopasdfghjklzxcvbnm
        abcdefghijklmnopqrstuvwxyz taskpilot123456 taskpilotpassword
      ]).freeze
    end

    def self.common?(password)
      candidate = password.strip.downcase
      COMMON.include?(candidate) || candidate.match?(/\A(.{1,12})\1+\z/m)
    end
  end
end
