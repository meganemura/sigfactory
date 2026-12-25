# frozen_string_literal: true

# What a type on one accessor of Writebook gives, with a test's fake among its
# values and without. For measuring only: a person read every write and wrote
# the types. It is no rule, and no type of the gem comes from here.
module AccessorTrial
  REAL = "singleton(::Net::HTTP)"
  TYPES = {
    "base" => "#{REAL} | ::ClientMetadataDocumentTestHelper::FakeHttp",
    "nofakes" => REAL, "notests" => REAL
  }.freeze
  TYPE = TYPES.fetch(ENV.fetch("PLACES_ARM", "base"))

  module Results
    def decide(...)
      super.map do |decision|
        next decision unless decision.owner == "::Oauth::ClientMetadataDocument" && decision.name == "http"

        decision.with(type: TYPE, reason: nil)
      end
    end
  end
end
Sigfactory::Results.singleton_class.prepend(AccessorTrial::Results)
