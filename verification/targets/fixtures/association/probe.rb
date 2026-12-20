# frozen_string_literal: true

# A synthetic direct-call control. Never load the target app or its database.
require "active_record"
require "json"

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
db = ActiveRecord::Base.connection
db.create_table(:repos) { |t| t.string :name; t.string :user_name }
db.create_table(:issues) { |t| t.bigint :repo_id; t.string :repo_name }

class Repo < ActiveRecord::Base
end

class Issue < ActiveRecord::Base
  belongs_to :repo

  def repo_name = repo.name
  def owner_name = repo.user_name
end

results = { ruby: RUBY_VERSION, active_record: ActiveRecord.version.to_s }
{ repo_name: [:name, "sample"], owner_name: [:user_name, "alice"] }.each do |method, (name, expected)|
  issue = Issue.new
  raise "unexpected initial association" unless issue.repo_id.nil? && issue.repo.nil?
  begin
    issue.public_send(method)
    raise "unexpected success"
  rescue NoMethodError => error
    raise unless error.receiver.nil? && error.name == name && error.backtrace_locations.first.base_label == method.to_s
    results[method] = { receiver: "nil", error: error.class.name, name: error.name }
  end
  issue.repo = Repo.new(name: "sample", user_name: "alice")
  raise "control depends on persisted ID" unless issue.repo_id.nil?
  value = issue.public_send(method)
  raise "control failed" unless value == expected
  results.fetch(method)[:assigned_unsaved_repo] = value
end
puts JSON.pretty_generate(results)
