# frozen_string_literal: true

# Disposable CodeTriage test process only. Build fetchers without calling GitHub.
require "json"
require "digest"

module ChangeCallersProbe
  module_function

  def sample(method, klass, warm, attached, owner, name)
    issue = Issue.new(number: 7)
    issue.repo = Repo.new(user_name: "local", name: "project") if attached
    supplied = Repo.new(user_name: ("explicit" if owner), name: ("override" if name)) if owner || name
    prior = issue.public_send(method, Repo.new(user_name: "cached", name: "old")) if warm
    events = []
    trace = TracePoint.new(:call, :c_call) do |tp|
      if issue.equal?(tp.self) && %i[owner_name repo_name repo number].include?(tp.method_id)
        events << tp.method_id
      elsif supplied && supplied.equal?(tp.self) && %i[user_name name].include?(tp.method_id)
        events << tp.method_id
      elsif tp.method_id == :initialize && tp.defined_class == klass
        events << :init
      elsif tp.method_id == :join && tp.self.equal?(File) && tp.path == klass.instance_method(:initialize).source_location.first
        events << :join
      end
    end
    begin
      value = trace.enable { supplied ? issue.public_send(method, supplied) : issue.public_send(method) }
      raise "wrong result" unless value.instance_of?(klass) && (!warm || prior.equal?(value))
      outcome = value.instance_variable_get(:@api_path)
    rescue NoMethodError, TypeError => e
      frame = e.backtrace_locations.first
      if e.is_a?(NoMethodError)
        raise unless e.receiver.nil? && frame.absolute_path == Rails.root.join("app/models/issue.rb").to_s
        outcome = "#{e.name}@#{frame.lineno}"
      else
        raise unless e.message.include?("nil") && e.backtrace_locations.any? { |f|
          f.absolute_path == klass.instance_method(:initialize).source_location.first && f.lineno == 6
        }
        outcome = "TypeError@join"
      end
    end
    memo = issue.instance_variable_get("@#{method}")
    raise "wrong cache" unless value.equal?(memo)
    { inputs: [warm, attached, owner, name], events: events, result: outcome, cached: !memo.nil? }
  end

  def run
    raise "test only" unless Rails.env.test?
    file = Rails.root.join("app/models/issue.rb").to_s
    src = File.binread(file)
    raise "wrong source" unless Digest::SHA256.hexdigest(src) == "85a0cd0f758c66f7ac7edd534fc076e606e6cab3602472d931456e9f9af754a9"
    classes = { fetcher: GithubFetcher::Issue, comments_fetcher: GithubFetcher::IssueComments }
    paths = %w[issue.rb repo.rb github_fetcher/issue.rb github_fetcher/issue_comments.rb github_fetcher/resource.rb]
    result = { ruby: RUBY_VERSION, rails: Rails.version, files: paths.to_h { |path|
      [path, Digest::SHA256.file(Rails.root.join("app/models", path)).hexdigest]
    }, edit: src.lines[58, 3].join.sub("repo.name", "repo&.name") }
    %i[before after].each do |version|
      Issue.class_eval(result[:edit], file, 59) if version == :after
      result[version] = classes.to_h do |method, klass|
        [method, [false, true].repeated_permutation(4).map { |bits| sample(method, klass, *bits) }]
      end
    end
    result
  end
end

File.open(ENV.fetch("SIGFACTORY_CHANGE"), "wx") { _1.puts JSON.pretty_generate(ChangeCallersProbe.run) }
