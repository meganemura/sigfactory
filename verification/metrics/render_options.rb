# frozen_string_literal: true

require_relative "format_bodies"

module RenderOptions
  KEYS = %i[json html plain body xml inline partial template action file stream callback status layout].freeze

  def self.shape(call)
    args = call.children.drop(2)
    return "empty" if args.empty?
    return "positional" unless args.size == 1 && %i[hash kwargs].include?(args.first.type)
    keys = args.first.children.map do |pair|
      return "dynamic" unless pair.type == :pair && pair.children.first.type == :sym
      key = pair.children.first.children.first
      if key == :json
        value = pair.children.last
        kind = %i[str dstr hash array ivar lvar send].include?(value.type) ? value.type : :other
        next :"json_#{kind}"
      end
      KEYS.include?(key) ? key : :other
    end
    keys.empty? ? "empty_hash" : keys.sort.join("+")
  end

  def self.reason(method)
    arms = FormatBodies.arms(method) or return
    shapes = arms.filter_map { |a| shape(FormatBodies.ending(a)) if FormatBodies.kind(a) == :render }
    shapes.sort.join("/").to_sym unless shapes.empty?
  end
end

if $PROGRAM_NAME == __FILE__
  abort "usage: render_options.rb ROOT..." if ARGV.empty?
  ARGV.each do |root|
    puts JSON.generate(YieldScope.measure(root, classifier: RenderOptions, unit: :render_methods))
  end
end
