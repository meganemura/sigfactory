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
  # question that comes each time is answered without reading it. The git
  # worktrees of a repository share one answer, since an allowed folder
  # already covers each branch that is checked out in it, and a worktree
  # only puts such a branch beside it. It knows nothing of Rails, Bundler,
  # or the commands.
  class Permission
    # Allows the runs of one environment, such as a CI job, and records
    # nothing. No file that sigfactory reads from the app can set it.
    VARIABLE = "SIGFACTORY_ALLOW_BOOT" #: String

    # The answer cannot be kept.
    class Unkept < StandardError; end

    attr_reader :root #: String

    # The folder the answer is kept for: the app's own, or, in a git
    # worktree, the app's folder in the main checkout.
    attr_reader :place #: String

    # @rbs @env: Hash[String, String?]

    # @rbs root: String
    # @rbs env: Hash[String, String?]
    def initialize(root, env: ENV.to_h) #: void
      # A link to an allowed folder is that folder, and an allowed link
      # that later leads elsewhere allows nothing there.
      @root = File.realpath(root)
      @place = in_main_checkout || @root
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
    def text = "#{@place}\n"

    # The app's folder in the main checkout, or nil where the app is in no
    # worktree. The worktree's .git file names a folder of the repository,
    # and it alone shows nothing, since an unpacked app can bring one that
    # names a repository somebody allowed. So the repository has to name
    # this worktree too, which only code that runs here can have it do.
    # The repository's own `commondir` is not read: it may name any folder.
    #: () -> String?
    def in_main_checkout
      top = @root
      top = File.dirname(top) until File.exist?(File.join(top, ".git")) || top == File.dirname(top)
      link = File.join(top, ".git")
      entry = named_in(link, "gitdir: ", top) or return
      entry = File.realpath(entry)
      entries = File.dirname(entry)
      return unless File.basename(entries) == "worktrees"

      back = named_in(File.join(entry, "gitdir"), "", entry) or return
      return unless File.join(File.realpath(File.dirname(back)), File.basename(back)) == link

      repository = File.dirname(entries)
      main = File.basename(repository) == ".git" ? File.dirname(repository) : repository
      # A repository may hold several apps, and the answer was for one.
      File.join(main, @root.delete_prefix(top)).delete_suffix("/")
    rescue SystemCallError
      nil
    end

    # The path that one of git's one-line files holds after the prefix; git
    # writes it relative to the file's folder where it is told to.
    # @rbs file: String
    # @rbs prefix: String
    # @rbs folder: String
    #: (String, String, String) -> String?
    def named_in(file, prefix, folder)
      return unless File.file?(file)

      line = File.binread(file).force_encoding(@root.encoding).chomp
      return if !line.valid_encoding? || line.include?("\0") || !line.start_with?(prefix)

      # Not expand_path alone, which would read a leading ~ as a home.
      path = line.delete_prefix(prefix)
      File.expand_path(File.absolute_path?(path) ? path : File.join(folder, path))
    end

    # nil where the data folder lies in the app, as with a container whose
    # home is the app's folder: a record there may have come with the app.
    #: () -> String?
    def record
      # The XDG specification has a relative path ignored.
      data = [@env["XDG_DATA_HOME"], @env["HOME"]&.then { File.join(_1, ".local/share") }].compact.find { File.absolute_path?(_1) }
      return unless data

      folder = File.join(real(data), "sigfactory", "allowed")
      inside = [@root, @place].any? { "#{real(folder)}/".start_with?("#{_1.delete_suffix("/")}/") }
      File.join(folder, Digest::SHA256.hexdigest(@place)) unless inside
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
