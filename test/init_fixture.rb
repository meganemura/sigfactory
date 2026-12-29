# frozen_string_literal: true

require "test_helper"
require "digest"

# The same initial project and diagnostics, with or without installed signatures.
module InitFixture
  def diagnostics(err)
    err.lines.reject { _1.match?(/\Asigfactory init \(\d+s elapsed\) /) }.join
  end

  # What sigfactory writes for itself or reads from the app, which a copy
  # that has not met sigfactory yet does not have.
  SET_UP = ["Steepfile", "config/sigfactory.rb", ".sigfactory", "sig/sigfactory"].freeze

  COLLECTION = ["rbs_collection.yaml", "rbs_collection.lock.yaml", ".gem_rbs_collection"].freeze

  # The diagnostics the first baseline shelves for the shop with no
  # collection.
  NO_COLLECTION_BASELINE = 31

  NEXT = <<~TEXT
    From here, sigfactory check prints what is new since the baseline, and sigfactory unchecked lists the query calls sigfactory could not check.
  TEXT

  private

  # A copy of the shop as it was before sigfactory: its bundle and
  # database, and none of what sigfactory writes. With collection, the app
  # keeps an RBS collection of its own.
  def bare(dir, collection: false)
    Shop.copy(dir, database: true)
    SET_UP.each { FileUtils.rm_rf(File.join(dir, _1)) }
    Shop::Collection.name_in(dir) if collection
  end

  # Every file's text and modification time, so a rewrite of the same text
  # shows too.
  # How many signature files sigfactory wrote. The number is read and not
  # stated: it follows what the running Ruby itself defines, which is one
  # file more or less from one Ruby to the next.
  def written(dir) = Dir.glob("sig/sigfactory/**/*.rbs", base: dir).size

  def tree(dir)
    Dir.glob("**/*", File::FNM_DOTMATCH, base: dir).sort.filter_map do |path|
      full = File.join(dir, path)
      [path, Digest::SHA256.file(full).hexdigest, File.mtime(full)] if File.file?(full) && !File.symlink?(full)
    end
  end
end
