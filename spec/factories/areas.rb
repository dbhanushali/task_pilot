FactoryBot.define do
  factory :area do
    organization
    name { Faker::Lorem.words(number: 2).join(" ").titleize }
    weight { 1 }
  end
end
