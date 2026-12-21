# frozen_string_literal: true

require "tmpdir"
require_relative "rescue_lexical"

module OriginA; end
module OriginB; end

Dir.mktmpdir do |dir|
  file = File.join(dir, "methods.rb")
  source = <<~TEXT
    class OriginSimple
      def sample = 1
    end
    module OriginMixin
      def sample = 2
    end
    class OriginA::Item
      def sample = 3
    end
    class OriginB::Item
      def sample = 4
    end
    module OriginA::Mixin
      def sample = 5
    end
  TEXT
  File.write(file, source)
  pins = %w[OriginSimple OriginMixin OriginA::Item OriginB::Item OriginA::Mixin].map do |name|
    RescueRuntime::Lexical.new(file, name, :sample)
  end
  pins.reverse.reduce(-> { load file }) { |inner, pin| -> { pin.during_load(&inner) } }.call
  owners = [OriginSimple, OriginMixin, OriginA::Item, OriginB::Item, OriginA::Mixin]
  pins.zip(owners, MethodOrigin.screen(file)).each do |pin, owner, shape|
    result = pin.origin(owner)
    raise result.inspect unless result[:status] == :observed && result[:shape] == shape
  end
  raise unless pins[2].origin(OriginB::Item)[:status] == :unconfirmed
  OriginA::Item.define_method(:sample) { 0 }
  raise unless pins[2].origin(OriginA::Item)[:status] == :unconfirmed
  File.write(file, source + "# changed\n")
  raise unless pins.first.origin(OriginSimple)[:status] == :unconfirmed
end
puts "five direct definitions, three negative controls"
