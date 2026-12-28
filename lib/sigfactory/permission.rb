# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "fileutils"

module Sigfactory
  # Whether the person at this computer has let sigfactory run the code of
  # the app in one folder. Reading the models starts the app, and a clone of
  # someone else's app must not start because a command was typed in it. The
  # answer is a file in the person's data folder and never one in the app,
  # since whoever wrote the app could then have given it. It holds for the
  # folder and not for its code: an app changes with every commit, and a
  # question that comes each time is answered without reading it. It knows
  # nothing of Rails, Bundler, or the commands.
  class Permission
    # Allows the runs of one environment, such as a CI job, and records
    # nothing. No file that sigfactory reads from the app can set it.
    VARIABLE = "SIGFACTORY_ALLOW_BOOT" #: String

    # The answer cannot be kept.
    class Unkept < StandardError; end

    attr_reader :root #: String

    # @rbs @env: Hash[String, String?]

    # @rbs root: String
    # @rbs env: Hash[String, String?]
    def initialize(root, env: ENV.to_h) #: void
      # A link to an allowed folder is that folder, and an allowed link
      # that later leads elsewhere allows nothing there.
      @root = File.realpath(root)
      @env = env
    end

    #: () -> bool
    def given?
      return true if @env[VARIABLE] == "1"

      path = record
      !path.nil? && File.file?(path) && File.read(path, encoding: "UTF-8") == text
    end

    #: () -> void
    def give
      path = record or raise Unkept, "neither XDG_DATA_HOME nor HOME names a folder outside the app"

      FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
      File.write(path, text)
    rescue SystemCallError => e
      raise Unkept, e.message
    end

    # Whether there was a record to take back.
    #: () -> bool
    def take_back
      path = record
      return false unless path && File.file?(path)

      File.delete(path)
      true
    rescue SystemCallError => e
      raise Unkept, e.message
    end

    private

    # The path itself, so that a person can read which folders are allowed.
    #: () -> String
    def text = "#{@root}\n"

    # nil where the data folder lies in the app, as with a container whose
    # home is the app's folder: a record there may have come with the app.
    #: () -> String?
    def record
      # The XDG specification has a relative path ignored.
      data = [@env["XDG_DATA_HOME"], @env["HOME"]&.then { File.join(_1, ".local/share") }].compact.find { File.absolute_path?(_1) }
      return unless data

      folder = File.join(real(data), "sigfactory", "allowed")
      File.join(folder, Digest::SHA256.hexdigest(@root)) unless "#{real(folder)}/".start_with?("#{@root.delete_suffix("/")}/")
    end

    # The path with the links of the part that exists followed.
    # @rbs path: String
    #: (String) -> String
    def real(path)
      return File.realpath(path) if File.exist?(path)

      above = File.dirname(path)
      above == path ? path : File.join(real(above), File.basename(path))
    end
  end
end
