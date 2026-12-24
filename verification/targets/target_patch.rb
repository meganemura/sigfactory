# frozen_string_literal: true

# The patch a target is measured with: <target>.patch beside its submodule,
# such as lobsters.patch. A target with no such file is measured as it is.
#
#   ruby verification/targets/target_patch.rb digest <checkout>
#   ruby verification/targets/target_patch.rb apply <checkout> <copy>
#
# <checkout> is the submodule, which no run changes: the patch goes on each
# copy that a run makes. `digest` prints a short name for the patch, or
# nothing, which goes into the names of the kept copies and into the kept
# numbers. `apply` fails when the patch does not fit the copy, so that no
# run measures the target without it in silence.
#
# It needs git and Ruby's standard library alone, since it runs before any
# bundle is installed.

require "digest"
require "fileutils"
require "open3"
require "tmpdir"

module TargetPatch
  Failed = Class.new(StandardError)

  def self.file(checkout) = "#{File.expand_path(checkout)}.patch"

  def self.digest(checkout)
    file = file(checkout)
    Digest::SHA256.file(file).hexdigest[0, 12] if File.file?(file)
  end

  def self.apply(checkout, copy, *options)
    patch = file(checkout)
    return unless File.file?(patch)

    # In a folder inside another repository, git apply skips each file that
    # is not that repository's, and exits 0. The ceiling keeps git from
    # finding it.
    ceiling = File.dirname(File.realpath(copy))
    said, status = Open3.capture2e({ "GIT_CEILING_DIRECTORIES" => ceiling }, "git", "-C", copy, "apply", *options, patch)
    raise Failed, "#{patch} does not apply to #{copy}, so nothing is measured:\n#{said}" unless status.success?
  end

  # The text of one file of the checkout as a run reads it.
  def self.read(checkout, path)
    source = File.join(checkout, path)
    patch = file(checkout)
    text = File.read(source, encoding: "UTF-8")
    return text unless File.file?(patch) && File.readlines(patch, chomp: true).include?("+++ b/#{path}")

    Dir.mktmpdir do |dir|
      copy = File.join(dir, path)
      FileUtils.mkdir_p(File.dirname(copy))
      File.write(copy, text)
      apply(checkout, dir, "--include=#{path}")
      File.read(copy, encoding: "UTF-8")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  command, checkout, copy = ARGV
  begin
    case command
    when "digest" then print TargetPatch.digest(checkout)
    when "apply" then TargetPatch.apply(checkout, copy)
    else abort "usage: target_patch.rb digest <checkout> | apply <checkout> <copy>"
    end
  rescue TargetPatch::Failed => e
    abort e.message
  end
end
