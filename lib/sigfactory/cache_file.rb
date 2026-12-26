# frozen_string_literal: true
# rbs_inline: enabled

require "fileutils"
require "json"

module Sigfactory
  # A JSON file under .sigfactory/cache/ that only saves time: a read that
  # finds nothing it can use, and a write that fails, both leave the caller
  # to do the work again. It knows nothing of what the file holds; the
  # caller keys it and checks what it reads.
  module CacheFile
    # What the file holds, or nil when there is no file or it does not parse.
    # @rbs path: String
    #: (String) -> untyped
    def self.read(path)
      JSON.parse(File.read(path, encoding: "UTF-8")) if File.file?(path)
    rescue JSON::ParserError, SystemCallError
      nil
    end

    # Writes the file beside a .gitignore that keeps the folder out of the
    # app's history: what it holds is of this machine. The file is renamed
    # into place, so another run never reads half of it.
    # @rbs path: String
    # @rbs data: untyped
    #: (String, untyped) -> void
    def self.write(path, data)
      folder = File.dirname(path)
      FileUtils.mkdir_p(folder)
      ignore = File.join(folder, ".gitignore")
      File.write(ignore, "*\n") unless File.file?(ignore)
      scratch = "#{path}.#{Process.pid}"
      File.write(scratch, JSON.generate(data), encoding: "UTF-8")
      File.rename(scratch, path)
    rescue SystemCallError, JSON::GeneratorError
      # A name of a library's file in another encoding may have no JSON.
      nil
    end
  end
end
