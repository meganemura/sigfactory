# frozen_string_literal: true

require "action_controller"
require_relative "callback_snapshot"

class SnapshotController < ActionController::Base
  before_action :reset
  before_action :load_record, only: %i[show edit]
  skip_before_action :load_record, only: :edit

  def show
    render plain: (@record ? "loaded" : "empty")
  end
  alias edit show

  private

  def reset
    @record = nil
  end

  def load_record
    @record = Object.new
  end
end

module SnapshotReplay
  Probe = VerifiedChanges::CallbackSnapshot
  EFFECTS = { reset: :clear, load_record: :set }.freeze

  def self.dispatch(action)
    status, _, body = SnapshotController.action(action).call(Rack::MockRequest.env_for("/"))
    result = +""
    body.each { |chunk| result << chunk }
    body.close if body.respond_to?(:close)
    raise "unexpected status" unless status == 200
    result
  end

  def self.check
    capture = -> { Probe.capture(SnapshotController) }
    baseline = capture.call
    { show: [:initialized, "loaded"], edit: [:unproven, "empty"] }.each do |action, (expected, text)|
      raise "verdict" unless Probe.check(baseline, capture.call, action, EFFECTS) == expected
      raise "execution" unless dispatch(action) == text
    end

    SnapshotController.skip_before_action :load_record, only: :show
    guarded = capture.call
    raise unless Probe.check(baseline, guarded, :show, EFFECTS) == :invalidated
    raise unless dispatch(:show) == "empty"

    SnapshotController.prepend_before_action :load_record
    moved = capture.call
    raise unless Probe.check(guarded, moved, :show, EFFECTS) == :invalidated
    raise unless dispatch(:show) == "empty"

    SnapshotController.class_eval { define_method(:reset) { @record = true } }
    raise unless Probe.check(moved, capture.call, :show, EFFECTS) == :invalidated
    raise unless dispatch(:show) == "loaded"

    SnapshotController.before_action(-> { nil })
    begin
      capture.call
      raise "opaque callback accepted"
    rescue Probe::Unknown
    end
    puts "Two action outcomes, three invalidations and one opaque callback checked."
  end
end

SnapshotReplay.check
