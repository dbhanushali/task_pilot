RSpec.describe Authentication::Input do
  let(:email) { "pilot+login@example.test" }
  let(:password) { "synthetic login passphrase" }
  let(:attributes) { { "email" => email, "password" => password } }

  it "accepts exactly the supported credential fields" do
    input = described_class.new(attributes)

    expect(input).to be_valid
    expect(input.email).to eq(email)
    expect(input.password).to eq(password)
    expect(input.errors).to be_empty
  end

  it "rejects non-object input and missing or extra fields" do
    [ nil, [], "credentials", { email: email }, attributes.merge("role" => "owner") ].each do |value|
      input = described_class.new(value)
      expect(input).not_to be_valid
      expect(input.errors).to eq(input: :invalid_keys)
    end
  end

  it "validates the email with the shared identity parser" do
    [ "\tperson@example.test", "person@registration-retired.invalid", "a" * 255 + "@example.test", 12, nil ]
      .each do |value|
      input = described_class.new(attributes.merge("email" => value))
      expect(input).not_to be_valid
      expect(input.errors).to have_key(:email)
      expect(input.email).to be_nil
    end
  end

  it "validates password type, encoding, length and NUL bytes" do
    [ nil, 123, "\xff".b, "é".dup.force_encoding(Encoding::ISO_8859_1), "pass\0word" ].each do |value|
      input = described_class.new(attributes.merge("password" => value))
      expect(input).not_to be_valid
      expect(input.errors).to eq(password: :invalid_format)
    end
    blank = described_class.new(attributes.merge("password" => "   "))
    expect(blank.errors).to eq(password: :required)
    long = described_class.new(attributes.merge("password" => "a" * (Registration::Input::MAX_PASSWORD_LENGTH + 1)))
    expect(long.errors).to eq(password: :too_long)
    ascii = described_class.new(attributes.merge("password" => "password".b))
    expect(ascii).to be_valid
  end

  it "detects bot submissions" do
    bot = described_class.new(attributes.merge("website" => "spam", "form_started_at" => Time.current.to_i - 10))
    expect(bot.errors).to include(website: :bot_detected)

    invalid = described_class.new(attributes.merge("website" => "", "form_started_at" => "not-a-number"))
    expect(invalid.errors).to include(form_started_at: :invalid_format)

    nil_value = described_class.new(attributes.merge("website" => "", "form_started_at" => nil))
    expect(nil_value.errors).to include(form_started_at: :invalid_format)

    fast = described_class.new(attributes.merge("website" => "", "form_started_at" => Time.current.to_i))
    expect(fast.errors).to include(form_started_at: :too_fast)

    valid_bot = described_class.new(attributes.merge("website" => "", "form_started_at" => Time.current.to_i - 10))
    expect(valid_bot).to be_valid
  end
end
