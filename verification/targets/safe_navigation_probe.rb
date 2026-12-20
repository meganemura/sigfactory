# frozen_string_literal: true

# One isolated test runner process. No model files or database rows are changed.
require "json"
require "digest"

module SafeNavigationProbe
  module_function

  def cache(issue, repo)
    return "cold" unless issue.association_cached?(:repo)
    association = issue.association(:repo)
    raise "unstable cache" unless association.loaded? && !association.stale_target?
    return "nil" if association.target.nil?
    raise "unexpected target" unless repo && association.target.equal?(repo) && repo.new_record?
    "assigned"
  end

  def sample(scenario)
    issue = Issue.new
    events = []
    unless %w[cold reader_error].include?(scenario)
      repo = Repo.new(name: scenario == "nil_name" ? nil : "sample")
      issue.repo = repo
      if scenario == "name_error"
        repo.define_singleton_method(:name) { events << "effect"; raise ArgumentError, "name failed" }
      end
    end
    if scenario == "reader_error"
      issue.define_singleton_method(:repo) { events << "effect"; raise ArgumentError, "reader failed" }
    end
    raise "unexpected key" if issue.repo_id
    before = cache(issue, repo)
    trace = TracePoint.new(:call, :return) do |tp|
      if tp.self.equal?(issue) && tp.method_id == :repo
        events << "read" if tp.event == :call
        if tp.event == :return && scenario != "reader_error"
          raise "unexpected reader value" unless tp.return_value.equal?(repo)
          events << (repo ? "object" : "nil")
        end
      elsif repo && tp.self.equal?(repo) && tp.method_id == :name && tp.event == :call
        events << "name"
      end
    end
    begin
      outcome = { returned: trace.enable { issue.repo_name } }
    rescue NoMethodError => e
      frame = e.backtrace_locations.first
      raise unless e.receiver.nil? && e.name == :name && frame.base_label == "repo_name" && frame.lineno == 60
      outcome = { raised: "NoMethodError", name: e.name, receiver: "nil", line: frame.lineno }
    rescue ArgumentError => e
      outcome = { raised: e.class.name, message: e.message }
    end
    raise "key changed" if issue.repo_id
    { before: before, events: events, outcome: outcome, after: cache(issue, repo) }
  end

  def run
    raise "test only" unless Rails.env.test?
    file = Rails.root.join("app/models/issue.rb").to_s
    src = File.binread(file)
    raise "wrong source" unless Digest::SHA256.hexdigest(src) == "85a0cd0f758c66f7ac7edd534fc076e606e6cab3602472d931456e9f9af754a9"
    raise "unexpected owner" unless Issue.instance_method(:repo_name).source_location == [file, 59]
    raise "custom nil lookup" if nil.respond_to?(:name, true) || nil.method(:method_missing).owner != BasicObject
    method = src.lines[58, 3].join
    changed = method.sub("repo.name", "repo&.name")
    result = { ruby: RUBY_VERSION, rails: Rails.version, digest: Digest::SHA256.hexdigest(src),
               original: method, edited: changed }
    %i[before after].each do |version|
      Issue.class_eval(changed, file, 59) if version == :after
      result[version] = %w[cold assigned nil_name reader_error name_error].to_h { [_1, sample(_1)] }
    end
    result
  end
end

File.open(ENV.fetch("SIGFACTORY_CHANGE"), "wx") { _1.puts JSON.pretty_generate(SafeNavigationProbe.run) }
