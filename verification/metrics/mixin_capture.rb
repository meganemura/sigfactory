# frozen_string_literal: true

require_relative "mixin_samples"

# One site in one serial load. Reserve before resolving the pair so that
# nested callbacks and exceptions cannot hide an attempted observation.
class MixinCapture
  def initialize(key, owner, declaration)
    raise ArgumentError unless MixinSamples.tuple?(key, 3)

    @key = key.dup.freeze
    @ids = {}.compare_by_identity
    @target = pair(owner, declaration).freeze
    @rows = []
    @count = @active = 0
    @closed = false
  end

  def record
    raise "closed log" if @closed

    index = @count
    @count += 1
    @rows << [*@key, index].freeze
    @active += 1
    begin
      observed = yield
      raise ArgumentError unless observed.is_a?(Array) && observed.size == 2

      @rows[index] = [*@key, index, *pair(*observed)].freeze
    ensure
      @active -= 1
    end
  end

  def close
    raise "active log" unless @active.zero?
    raise "closed log" if @closed

    @closed = true
    [@key, @count, @target, @rows.freeze].freeze
  end

  private

  def pair(owner, mod)
    raise ArgumentError unless Module === owner && Module === mod

    [owner, mod].map { |obj| @ids[obj] ||= @ids.size }
  end
end
