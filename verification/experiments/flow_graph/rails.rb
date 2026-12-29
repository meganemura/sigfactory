# frozen_string_literal: true

# A separate sensitivity analysis, never a source of graph experiment inputs.
require_relative "measure"
require File.expand_path("../input", ENV.fetch("CHAIN"))

class RailsTrial < Flow
  # Conditional on every selected call following the named library protocol.
  # Several methods have common non-Rails names. Dispatch needs runtime review.
  TAGS = %i[blank? present? html_safe? in? acts_like? duplicable?
            persisted? destroyed? new_record? previously_new_record? previously_persisted?
            saved_changes? changed? valid? invalid? save update touch
            head stale? turbo_frame_request? xhr?
            local? ssl? get? post? patch? delete? put?].to_h { [_1, "bool"] }
    .merge(%i[humanize titleize camelize underscore dasherize demodulize pluralize
              singularize parameterize truncate squish strip_heredoc to_fs].to_h { [_1, "String"] })
    .merge(params: "ActionController::Parameters", request: "ActionDispatch::Request",
           response: "ActionDispatch::Response", html_safe: "ActiveSupport::SafeBuffer",
           milliseconds: "ActiveSupport::Duration", seconds: "ActiveSupport::Duration",
           minutes: "ActiveSupport::Duration", hours: "ActiveSupport::Duration",
           days: "ActiveSupport::Duration", weeks: "ActiveSupport::Duration",
           months: "ActiveSupport::Duration", years: "ActiveSupport::Duration").freeze

  def measure(lib)
    solve(lib)
    base = answers.keys.to_set
    baseline = answers
    original = graph.rows.dup
    TAGS.to_h do |name, tag|
      targets = @calls.select { |id, (_, message)| message == name && !base.include?(id) }.keys
      targets.each do |id|
        graph.rows[id] = original[id].reject { _1.kind == :library }
        graph.add(id, :assumption, literal: tag, requires: [name])
      end
      solve(lib) unless targets.empty?
      delta = slots.values.map { |ids| ids.count { !base.include?(_1) && answers[_1] } }
      raise "Lost answer" unless ((base - answers.keys) & slots.values.flatten).empty?
      targets.each { |id| graph.rows[id] = original.fetch(id) }
      @answers = baseline
      [name, [targets.size, *delta]]
    end
  end
end

raise "Four pinned apps required" unless ARGV.size == 4
apps = ARGV.map { |root| RailsTrial.new.prepare(Input.read(root), true).measure(Library.for(root)) }
rows = RailsTrial::TAGS.map do |name, tag|
  counts = apps.map { _1.fetch(name) }
  [name, tag, counts.transpose.map(&:sum), counts.map { _1.drop(1).sum }]
end
puts JSON.generate(rows.sort_by { |name, _, totals, _| [-totals.drop(1).sum, name.to_s] })
