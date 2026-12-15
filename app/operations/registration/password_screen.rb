module Registration
  module PasswordScreen
    # The gem's checker matches substrings. Index its default list once for whole-password matches.
    COMMON = begin
      filename = PasswordBlocklist::Checker::FILES.fetch(PasswordBlocklist::Checker::DEFAULT_SIZE)
      path = File.join(Gem.loaded_specs.fetch("password_blocklist").full_gem_path, "data", filename)
      File.foreach(path, chomp: true).to_set(&:downcase).merge(%w[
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
