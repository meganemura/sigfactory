# frozen_string_literal: true

# How far a type on the readers of `mattr_accessor` and `cattr_accessor` would
# reach. For measuring only, on two pinned apps: a person read every write of
# each accessor and wrote the type that holds them all. It is no rule, and no
# type of the gem comes from here.
#
#   PLACES_ARM=base    nothing added
#   PLACES_ARM=texts   the accessors whose writes the checker can type today
#   PLACES_ARM=objects also the ones that hold an object of a gem's class
#   PLACES_ARM=calls   also what that object's `render` gives
module AccessorTrial
  ARMS = %w[base texts objects calls].freeze
  ARM = ARMS.index(ENV.fetch("PLACES_ARM", "base")) or abort("no such arm")

  # [owner, name] => [the first arm that has it, the type]
  TYPES = {
    ["::Oauth::ClientMetadataDocument", "http"] => [1, "singleton(::Net::HTTP) | ::ClientMetadataDocumentTestHelper::FakeHttp"],
    ["::InlineScriptHashes", "last_script_sources"] => [1, "::Array[untyped]?"],
    ["::Page", "preview_renderer"] => [2, "::Redcarpet::Markdown"],
    ["::ActionText::Markdown", "renderer"] => [2, "::Redcarpet::Markdown | ::Proc"]
  }.freeze

  module Results
    def decide(...)
      super.map do |decision|
        arm, type = TYPES[[decision.owner, decision.name]]
        next decision unless arm && arm <= ARM

        warn "accessor trial: #{decision.owner} #{decision.name} #{decision.type.inspect} -> #{type}" unless decision.type == type
        decision.with(type:, reason: nil)
      end
    end
  end

  module Writer
    def write(...)
      super.transform_values do |text|
        next text unless text.include?("class ::Redcarpet::Markdown\n") && ARM >= 2

        text = text.sub(/(def self\.new: .*-> )untyped$/, '\1::Redcarpet::Markdown')
        ARM >= 3 ? text.sub(/(def render: .*-> )untyped$/, '\1::String') : text
      end
    end
  end
end
Sigfactory::Results.singleton_class.prepend(AccessorTrial::Results)
Sigfactory::Signatures::Writer.prepend(AccessorTrial::Writer)
