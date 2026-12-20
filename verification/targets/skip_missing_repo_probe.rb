# frozen_string_literal: true

# Isolated Rails test process. Stop at the GitHub and database boundaries.
require "digest"
require "json"

module SkipMissingRepoProbe
  User = Struct.new(:github, :skip_issues_with_pr?)
  Sub = Struct.new(:repo, :issue_assignments, :email_limit)
  module Transport
    def call(retry_on_bad_token:)
      raise "unexpected retry" unless retry_on_bad_token == 3
      Thread.current[:repair_events] << @api_path
      self
    end

    def as_json
      if is_a?(GithubFetcher::IssueComments)
        %w[zoe amy zoe].map { { "user" => { "login" => _1 } } }
      else
        { "state" => "open", "number" => 7 }
      end
    end

    def response
      raise "unexpected network access"
    end
  end

  module_function

  def sample(mode, local_owner, local_name, owner, name, warm, comments)
    events = Thread.current[:repair_events] = []
    issue = Issue.new(number: 7, state: "open")
    issue.repo = Repo.new(user_name: ("local" if local_owner), name: ("project" if local_name)) if local_owner || local_name
    supplied = Repo.new(user_name: ("explicit" if owner), name: ("override" if name)) if owner || name
    cached = Repo.new(user_name: "cached", name: "old")
    issue.fetcher(cached) if warm
    issue.comments_fetcher(cached) if comments
    issue.define_singleton_method(:update!) do |attributes|
      raise "wrong update" unless attributes[:number] == 7 && attributes[:state] == "open"
      events << "write"
      true
    end
    user = User.new(mode == "reject" ? "amy" : "other", false)
    result = case mode
             when "update" then issue.update_issue!(supplied)
             when "comments" then issue.commenting_users(supplied)
             when "valid", "offline"
               issue.valid_for_user?(user, can_access_network: mode == "valid", repo: supplied)
             else
               writes = Object.new
               writes.define_singleton_method(:create) do |issue_id:, delivered: false|
                 events << (delivered ? "delivered" : "queued")
               end
               sub = Sub.new(supplied, writes, 1)
               assigner = IssueAssigner.new(user, [sub], can_access_network: true)
               assigner.define_singleton_method(:issues_for_sub) do |_|
                 raise "reselected deferred issue" if events.include?("select") && !events.include?("delivered")
                 events << "select"
                 events.count("select") == 1 ? [issue] : []
               end
               assigner.assign!
               "done"
             end
    events << { nil => "skip", true => "true", false => "false", ["amy", "zoe"] => "sorted", "done" => "done" }.fetch(result)
  rescue NoMethodError => e
    raise unless e.receiver.nil? && %i[user_name name].include?(e.name)
    events << "missing_#{e.name}"
  rescue TypeError => e
    raise unless e.message.include?("nil") && e.backtrace_locations.any? { _1.base_label == "join" }
    events << "join_error"
  end

  def run
    raise "test only" unless Rails.env.test?
    GithubFetcher::Resource.prepend(Transport)
    paths = %w[issue issue_assigner repo github_fetcher/issue github_fetcher/issue_comments github_fetcher/resource]
    files = paths.to_h { |p| [p, Digest::SHA256.file(Rails.root.join("app/models/#{p}.rb")).hexdigest] }
    rows = %w[update comments valid offline assign reject].to_h do |mode|
      [mode, [false, true].repeated_permutation(6).to_h do |bits|
        [bits.map { _1 ? 1 : 0 }.join, sample(mode, *bits)]
      end]
    end
    { ruby: RUBY_VERSION, rails: Rails.version, files: files, rows: rows }
  end
end

File.open(ENV.fetch("SIGFACTORY_REPAIR"), "wx") { _1.puts JSON.generate(SkipMissingRepoProbe.run) }
