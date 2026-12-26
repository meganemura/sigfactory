# frozen_string_literal: true
# The paths and the environment of a booted app, read and never replaced.
# [name, nil, run-time value, target]
SHOP = { "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/services/overrides/error_summary_override.rb" => "# stock Errors\n", "app/models/library_reads.rb" => <<~RUBY } }.freeze
  class LibraryReads
    def location = Rails.root.join("config")
    def assets = Rails.public_path.join("assets")
    def configured = Rails.application.config.root
    def current = Rails.env
    def testing = Rails.env.test?
    def nearby = Rails.env.local?
    def staging = Rails.env.staging?
    def loud = Rails.env.upcase
    def said = ActiveModel::Errors.new(self).full_messages
    def joined = ActiveModel::Errors.new(self).full_messages.join(", ")
  end
RUBY
CASES = [
  ["AP root", nil, 'Pathname.new("/app/config")', "LibraryReads#location"],
  ["AP public path", nil, 'Pathname.new("/app/public/assets")', "LibraryReads#assets"],
  ["AP configured root", nil, 'Pathname.new("/app")', "LibraryReads#configured"],
  ["AP default question", nil, "false", "LibraryReads#testing"],
  ["AP local question", nil, "true", "LibraryReads#nearby"],
  ["AP own question", nil, "false", "LibraryReads#staging"],
  ["AP text of the environment", nil, '"DEVELOPMENT"', "LibraryReads#loud"],
  ["AP messages", nil, '["is lost", 7]', "LibraryReads#said"],
  ["AP joined messages", nil, '"is lost, 7"', "LibraryReads#joined"]
].freeze
