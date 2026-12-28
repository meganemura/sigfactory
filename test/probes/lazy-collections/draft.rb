# frozen_string_literal: true

# CheckHandTest supplies draft result types. With Active Support loaded,
# the first four methods return Lazy even for an empty input.
class Catalog
  def labels(names)
    names.lazy.map do |name|
      next nil if name.empty?

      name.strip
    end.compact_blank
  end

  def self.filtered = [1].lazy.excluding(2)
  def picked = [{ id: 1 }].lazy.pluck(:id)

  def remaining
    items = [1].lazy.without(2)
    return (items)
  end

  def materialized = [1].lazy.compact_blank.to_a
  def eager = [1].lazy.to_a.compact_blank
  def twice = [1].lazy.compact_blank.to_a.compact_blank
  def added = [1].lazy.including(2)
  def discarded = ([1].lazy.compact_blank; [1].compact_blank)
  def stream = [1].lazy.compact_blank
end
