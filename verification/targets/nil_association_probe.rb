# frozen_string_literal: true

# Run only in the disposable pinned Rails test checkout.
require "json"
require "digest"

module NilAssociationProbe
  module_function

  def snapshot(issue, assigned)
    cached = issue.association_cached?(:repo)
    association = issue.association(:repo) if cached
    reader = issue.method(:repo)
    {
      fresh: issue.new_record?, key: issue.repo_id, cached: cached,
      loaded: association&.loaded?, stale: association&.stale_target?,
      assigned: !!(assigned && association && association.target.equal?(assigned) && assigned.new_record?),
      generated: reader.owner == Issue.generated_association_methods,
      defined_on_nil: nil.respond_to?(:name, true) ||
        [nil.public_methods, nil.protected_methods, nil.private_methods].any? { _1.include?(:name) },
      fallback: nil.method(:method_missing).owner.name
    }
  end

  def sample(issue, assigned = nil)
    before = snapshot(issue, assigned)
    events = []
    trace = TracePoint.new(:call, :return, :c_call, :raise) do |tp|
      events << [:raise, tp.raised_exception.class.name] if tp.event == :raise
      if tp.self.equal?(issue) && %i[repo_name repo].include?(tp.method_id)
        if tp.event == :call
          events << [tp.method_id, tp.defined_class.to_s]
        elsif tp.event == :return && tp.method_id == :repo
          value = tp.return_value
          events << [:target, value.equal?(nil) ? "nil" : assigned && value.equal?(assigned) ? "assigned" : "other"]
        end
      elsif ActiveRecord::Associations::BelongsToAssociation === tp.self &&
            tp.self.owner.equal?(issue) && tp.self.reflection.name == :repo
        if tp.event == :call && %i[reload find_target].include?(tp.method_id)
          events << [tp.method_id]
        elsif tp.event == :return && tp.method_id == :find_target?
          events << [:find_target?, tp.return_value]
        end
      end
    end
    begin
      outcome = { returned: trace.enable { issue.repo_name } }
    rescue NoMethodError => e
      frame = e.backtrace_locations.first
      outcome = { exception: e.class.name, name: e.name, nil_receiver: e.receiver.equal?(nil),
                  file: frame.absolute_path.delete_prefix("#{Rails.root}/"), line: frame.lineno,
                  method: frame.base_label }
    end
    { before: before, events: events, outcome: outcome }
  end

  def run
    raise "test only" unless Rails.env.test?
    path = Rails.root.join("app/models/issue.rb").to_s
    raise "unexpected source" unless Issue.instance_method(:repo_name).source_location == [path, 59]
    reflection = Issue.reflect_on_association(:repo)
    raise "unexpected association" unless reflection.macro == :belongs_to && reflection.foreign_key == "repo_id" &&
      reflection.klass == Repo && reflection.options.empty?
    issue = Issue.new
    observed = sample(issue)
    repo = Repo.new(name: "sample")
    issue.repo = repo
    control = sample(issue, repo)
    dir = File.join(Gem.loaded_specs.fetch("activerecord").full_gem_path, "lib/active_record/associations")
    { ruby: RUBY_VERSION, rails: Rails.version, active_record: ActiveRecord.version.to_s,
      app: %w[app/models/issue.rb app/models/repo.rb db/schema.rb].to_h { [_1, Digest::SHA256.file(Rails.root.join(_1)).hexdigest] },
      implementation: %w[singular_association.rb belongs_to_association.rb association.rb].to_h do |file|
        [file, Digest::SHA256.file(File.join(dir, file)).hexdigest]
      end, observed: observed, control: control }
  end
end

File.open(ENV.fetch("SIGFACTORY_FINDING"), "wx") { _1.puts JSON.pretty_generate(NilAssociationProbe.run) }
