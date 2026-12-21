# frozen_string_literal: true

require "action_controller"

module Tracing
  extend ActiveSupport::Concern
  included do
    before_action :first
    register { :opaque }
    before_action :last
  end
end

traces = [false, true].map do |adds_hook|
  host = Class.new(ActionController::Base)
  host.define_singleton_method(:register) { |&block| before_action(block.call) if adds_hook }
  host.include(Tracing)
  host._process_action_callbacks.map(&:filter).select { %i[first opaque last].include?(_1) }
end
raise "expected distinct completions" unless traces == [%i[first last], %i[first opaque last]]
puts "One source block produced two different registration lists."
