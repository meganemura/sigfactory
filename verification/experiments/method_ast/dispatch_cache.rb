# frozen_string_literal: true

# One live receiver, public selector and fixed verification context.
# A caller must create a new cache when other proof inputs change.
class DispatchCache
  Entry = Data.define(:prefix, :method, :continuations, :proof)
  attr_reader :entry

  def initialize(receiver, selector)
    @receiver = receiver
    # Materialize before taking any Method snapshots. This changes
    # Method equality on Ruby 3.4 even for an inherited definition.
    @singleton = receiver.singleton_class
    @selector = selector
  end

  # Resolve on every check. Only the expensive proof can be skipped.
  # A failed or raising check must never leave the old proof installed.
  def check
    previous = @entry
    @entry = nil
    selected = public_definition
    return :unresolved unless selected

    chain = @singleton.ancestors
    cursor = 0
    current = selected
    continuations = []
    loop do
      cursor += 1 while cursor < chain.size && !chain[cursor].equal?(current.owner)
      return :unresolved if cursor == chain.size
      cursor += 1
      # CRuby experiment. Unknown bytecode cannot certify a terminal body.
      code = RubyVM::InstructionSequence.of(current)
      return :unresolved unless code
      break unless calls_super?(code.to_a)
      current = current.super_method
      return :unresolved unless current
      continuations << current
    end
    prefix = chain.take(cursor).freeze
    if previous && previous.prefix == prefix && previous.method == selected &&
       previous.continuations == continuations
      @entry = previous
      return :reused
    end

    proof = yield selected
    return :rejected unless proof
    @entry = Entry.new(prefix, selected, continuations.freeze, proof)
    :checked
  end

  private

  def calls_super?(array)
    return true if %i[invokesuper invokesuperforward defined].include?(array.first)
    array.any? { |element| element.is_a?(Array) && calls_super?(element) }
  end

  def public_definition
    selected = Object.instance_method(:public_method).bind_call(@receiver, @selector)
    # Reject a synthetic Method supplied through respond_to_missing?.
    selected if selected.owner.public_instance_methods(false).include?(@selector)
  rescue NameError
    nil
  end
end
