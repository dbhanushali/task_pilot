RSpec.describe "Registration input" do
  let(:password) { "  café ciel — blue forest  " }
  let(:attributes) do
    {
      name: "  Zoë O’Connor 雷  ",
      organization_name: "  R&D — Atelier  ",
      email: "  Zoe+work@example.com  ",
      password: password,
      password_confirmation: password,
      terms_accepted: true,
      privacy_acknowledged: true
    }
  end

  def build_input(attributes)
    Registration::Input.new(attributes)
  end

  it "accepts realistic names, Unicode passphrases and a plus-address with string keys" do
    input = build_input(attributes.stringify_keys)

    expect(input.errors).to be_empty
    expect(input.name).to eq("Zoë O’Connor 雷")
    expect(input.organization_name).to eq("R&D — Atelier")
    expect(input.email).to eq("Zoe+work@example.com")
  end

  it "rejects a body that is not a hash and rejects unknown and duplicate keys" do
    expect(build_input([]).errors).to eq(input: :invalid_type)
    expect(build_input(attributes.merge(accepted_at: "2000-01-01")).errors).to eq(input: :invalid_keys)
    expect(build_input(attributes.merge("email" => "other@example.com")).errors).to eq(input: :invalid_keys)
  end

  it "requires every field and rejects blank strings" do
    attributes.each_key do |field|
      expect(build_input(attributes.except(field)).errors).to include(field => :required)
    end
    %i[name organization_name email password password_confirmation].each do |field|
      expect(build_input(attributes.merge(field => "  \t")).errors).to include(field => :blank)
    end
  end

  it "rejects non-string and invalid-encoding data without coercion" do
    malformed = "\xff".dup.force_encoding(Encoding::UTF_8)
    %i[name organization_name email password password_confirmation].each do |field|
      [ [], {}, 14, true ].each do |value|
        expect(build_input(attributes.merge(field => value)).errors).to include(field => :invalid_type)
      end
      [ malformed, "a".encode(Encoding::UTF_16LE) ].each do |value|
        expect(build_input(attributes.merge(field => value)).errors).to include(field => :invalid_encoding)
      end
    end
    expect(build_input(attributes.merge(malformed => "value")).errors).to eq(input: :invalid_keys)
  end

  it "rejects oversized names, non-meaningful names and embedded controls" do
    %i[name organization_name].each do |field|
      expect(build_input(attributes.merge(field => "é" * 101)).errors).to include(field => :too_long)
      expect(build_input(attributes.merge(field => "1234567890")).errors).not_to have_key(field)
      expect(build_input(attributes.merge(field => "!!!")).errors).to include(field => :invalid_format)
      expect(build_input(attributes.merge(field => "A\u0000B")).errors).to include(field => :invalid_format)
      expect(build_input(attributes.merge(field => "A\u202EB")).errors).to include(field => :invalid_format)
    end
  end

  it "rejects invalid or oversized email independently of ownership" do
    [ "not-an-email", "a@example.com,b@example.com", "a\n@example.com", "é@example.com", "K@example.com", "\0a@example.com" ].each do |email|
      expect(build_input(attributes.merge(email: email)).errors).to include(email: :invalid_format)
    end
    expect(build_input(attributes.merge(email: "#{"a" * 245}@example.com")).errors).to include(email: :too_long)
  end

  it "requires literal true for both policy acknowledgements" do
    %i[terms_accepted privacy_acknowledged].each do |field|
      [ false, "true", "yes", "1", 1, [], {}, "" ].each do |value|
        expect(build_input(attributes.merge(field => value)).errors).to include(field => :not_accepted)
      end
    end
  end

  it "requires an exact confirmation without trimming or Unicode normalization" do
    expect(build_input(attributes.merge(password_confirmation: password.strip)).errors).to include(password_confirmation: :mismatch)
    expect(build_input(attributes.merge(password_confirmation: password.unicode_normalize(:nfd))).errors).to include(password_confirmation: :mismatch)
  end

  it "blocks common whole passwords and predictable repeats before hashing" do
    expect(OpenSSL::KDF).not_to receive(:scrypt)
    [ "Qwerty123456789", "  1234567890QWERTYUIOP  ", "password123456789", "passwordpassword",
      "123456789012345", "a" * 15, "a" * 72, "é" * 36, "🌿" * 128 ].each do |weak|
      input = build_input(attributes.merge(password: weak, password_confirmation: weak))
      expect(input.errors).to eq(password: :too_common)
      expect(input.to_json).not_to include(weak)
      expect { input.password_digest }.to raise_error(ArgumentError)
    end
  end

  it "screens normalized whole blocklist entries without rejecting partial matches" do
    weak = "  SpringField  "
    expect(build_input(attributes.merge(password: weak, password_confirmation: weak)).errors).to eq(password: :too_common)
    partial = "springfiel"
    expect(build_input(attributes.merge(password: partial, password_confirmation: partial)).errors).to be_empty
  end

  it "accepts 8 through 128 Unicode code points without truncation" do
    [ "short", "é" * 7 ].each do |too_short|
      expect(build_input(attributes.merge(password: too_short, password_confirmation: too_short)).errors).to include(password: :too_short)
    end
    [ "River7!x", "amber oak river", "a" * 71 + "z", "é" * 35 + "à", "river path " + "x" * 117,
      "🌿" * 127 + "🌲", "Qwerty123456789 beside a frozen river" ].each do |within_limit|
      accepted = build_input(attributes.merge(password: within_limit, password_confirmation: within_limit))
      expect(accepted.errors).to be_empty
      expect(Registration::PasswordDigest.matches?(accepted.password_digest, within_limit)).to be(true)
    end
    [ "a" * 129, "é" * 129, "🌿" * 129 ].each do |too_long|
      expect(build_input(attributes.merge(password: too_long, password_confirmation: too_long)).errors).to include(
        password: :too_long, password_confirmation: :too_long
      )
    end
    expect(build_input(attributes.merge(password: password + "\u0000")).errors).to include(password: :invalid_format)
  end

  it "hashes only valid input, keeps exact bytes, and never exposes credentials in errors or inspection" do
    input = build_input(attributes)
    digest = input.password_digest
    expect(digest).not_to include(password)
    expect(digest).not_to eq(build_input(attributes).password_digest)
    expect(Registration::PasswordDigest.matches?(digest, password)).to be(true)
    expect(Registration::PasswordDigest.matches?(digest, password.strip)).to be(false)
    expect(Registration::PasswordDigest.matches?(digest, password.unicode_normalize(:nfd))).to be(false)
    expect(input.inspect).not_to include(password)
    expect(input.to_s).not_to include(password)

    invalid = build_input(attributes.merge(password_confirmation: "not the same secret"))
    expect(invalid.errors.inspect).not_to include("not the same secret", password)
    expect { invalid.password_digest }.to raise_error(ArgumentError, "Registration input is invalid")
  end

  it "takes its own copy of the password before the caller can mutate the string" do
    supplied = password.dup
    input = build_input(attributes.merge(password: supplied))
    supplied.replace("other value")
    expect(Registration::PasswordDigest.matches?(input.password_digest, password)).to be(true)
  end

  it "omits credentials from structured logging and JSON serialization" do
    input = build_input(attributes)
    expect(input.as_json).to eq("errors" => {})
    expect(input.to_json).not_to include(password, input.password_digest)
  end

  it "detects bot submissions" do
    bot = build_input(attributes.merge("website" => "spam", "form_started_at" => Time.current.to_i - 10))
    expect(bot.errors).to include(website: :bot_detected)

    invalid = build_input(attributes.merge("website" => "", "form_started_at" => "not-a-number"))
    expect(invalid.errors).to include(form_started_at: :invalid_format)

    nil_value = build_input(attributes.merge("website" => "", "form_started_at" => nil))
    expect(nil_value.errors).to include(form_started_at: :invalid_format)

    fast = build_input(attributes.merge("website" => "", "form_started_at" => Time.current.to_i))
    expect(fast.errors).to include(form_started_at: :too_fast)
  end

  it "uses the existing Rails filter for passwords and confirmation keys" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    expect(filter.filter(password: password, password_confirmation: password)).to eq(
      password: "[FILTERED]", password_confirmation: "[FILTERED]"
    )
  end
end
