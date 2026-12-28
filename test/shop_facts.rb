# frozen_string_literal: true

require "bundler"
require "digest"
require "fileutils"
require "open3"
require "rbconfig"
require "tmpdir"

# The facts of the invented app under test/fixture/shop, which no commit
# holds: they are what sigfactory reads from the booted shop, so each change
# of lib/ or the shop can change them. The first process that asks boots
# the shop once and keeps a copy with its facts under tmp/shops/, by a digest of
# everything the facts are made from. Every later process reads that copy.
# It needs sigfactory loaded and nothing of the tests, so the scripts of
# verification/ ask it too.
module ShopFacts
  ROOT = File.expand_path("..", __dir__)
  SHOP = File.join(ROOT, "test/fixture/shop")
  COLLECTION = File.join(ROOT, "test/fixture/collection")
  COLLECTION_FILES = %w[rbs_collection.yaml rbs_collection.lock.yaml].freeze
  INSTALLED = File.join(COLLECTION, ".gem_rbs_collection")
  KEPT = File.join(ROOT, "tmp/shops")

  # The Ruby whose sigfactory wrote the committed signatures. They hold what
  # Ruby defines where a library adds to it, so another Ruby writes others.
  SIGNATURES_RUBY = "4.1"

  # What no copy of the shop holds: the database, the logs, and what a run
  # of sigfactory in the fixture itself leaves there.
  DATABASE = "db/development.sqlite3"
  LEFT_OUT = [DATABASE, *%w[log tmp .sigfactory/facts.json .sigfactory/facts .sigfactory/results.json .sigfactory/cache]].freeze

  # Copies kept from earlier code. A person goes back and forth between
  # two branches, and each copy takes a few megabytes.
  MOST = 4

  # Why the shop cannot boot, nil when it can: its bundle is not there in
  # a fresh checkout.
  def self.missing
    return @missing if defined?(@missing)

    bundled = system(Bundler.unbundled_env, RbConfig.ruby, "-S", "bundle", "check", chdir: SHOP, out: File::NULL, err: File::NULL, unsetenv_others: true)
    @missing = ("the fixture's bundle is not installed (cd test/fixture/shop && bundle install)" unless bundled)
  end

  # The shop with its facts, and with the signatures this Ruby writes.
  def self.dir
    @dir ||= kept("shop", inputs(SHOP)) do |dir|
      lay_shop(dir)
      # The committed signatures stay as they are on the Ruby that wrote
      # them, so a test sees where a change left them behind.
      run(dir, Sigfactory::Inputs::RUBY == SIGNATURES_RUBY ? "facts" : "rbs")
      keep_library_texts(dir)
    end
  end

  # Types from bodies ask the gems' texts for more than the shop itself does.
  # Each test that turns them on read those texts anew, about 5 s each time.
  def self.keep_library_texts(dir)
    Dir.mktmpdir do |inferring|
      FileUtils.cp_r(File.join(dir, "."), inferring)
      File.write(File.join(inferring, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      run(inferring, "facts")
      cache = ".sigfactory/cache/libraries.json"
      FileUtils.cp(File.join(inferring, cache), File.join(dir, cache))
    end
  end

  # The same shop with the RBS collection installed, and what sigfactory
  # writes there.
  def self.collection_dir
    @collection_dir ||= kept("collection", inputs(SHOP) + COLLECTION_FILES.map { File.join(COLLECTION, _1) }) do |dir|
      lay_shop(dir)
      COLLECTION_FILES.each { FileUtils.cp(File.join(COLLECTION, _1), dir) }
      File.symlink(INSTALLED, File.join(dir, ".gem_rbs_collection"))
      run(dir, "rbs")
    end
  end

  # A database with the shop's schema and no rows, which every copy that
  # boots starts from. Loading the schema boots the app, so it is kept as the
  # facts are.
  def self.database
    @database ||= File.join(kept("database", shop_files(SHOP) + [__FILE__]) do |dir|
      Dir.mktmpdir do |shop|
        lay_shop(shop)
        output, status = Open3.capture2e(Bundler.unbundled_env, RbConfig.ruby, "bin/rails", "db:schema:load", chdir: shop, unsetenv_others: true)
        raise "db:schema:load failed in #{shop}:\n#{output}" unless status.success?

        FileUtils.mkdir_p(dir)
        FileUtils.cp(File.join(shop, DATABASE), dir)
      end
    end, File.basename(DATABASE))
  end

  # Copies the shop's own files, with no facts.
  def self.lay_shop(dir)
    FileUtils.mkdir_p(dir)
    Dir.children(SHOP).each { |entry| FileUtils.cp_r(File.join(SHOP, entry), dir) unless LEFT_OUT.include?(entry) }
    LEFT_OUT.each { FileUtils.rm_rf(File.join(dir, _1)) }
    FileUtils.rm_f(Dir[File.join(dir, "db/*.sqlite3*")])
  end

  # The folder of the sigfactory that is loaded, which may be another
  # checkout's: bin/probe runs a base in this checkout's shop.
  def self.sigfactory = @sigfactory ||= File.expand_path("../../..", Object.const_source_location("Sigfactory::Workspace").first)

  # The shop's own files.
  def self.shop_files(shop)
    out = LEFT_OUT.map { File.join(shop, _1) }
    Dir.glob("**/*", File::FNM_DOTMATCH, base: shop).map { File.join(shop, _1) }.reject { |path| path.include?(".sqlite3") || out.any? { path == _1 || path.start_with?("#{_1}/") } }
  end

  # Every file that the facts are made from.
  def self.inputs(shop)
    own = %w[lib/**/* exe/* Gemfile.lock].flat_map { Dir.glob(_1, base: sigfactory).map { |path| File.join(sigfactory, path) } }
    shop_files(shop) + own + [__FILE__]
  end

  # The folder made from these files, made now where there is none. The
  # processes of a test run ask at once: one makes it, and the rest wait.
  def self.kept(name, files)
    raise missing if missing

    key = Digest::SHA256.new
    key << RUBY_DESCRIPTION
    files.select { File.file?(_1) }.sort.each { key << _1.delete_prefix(sigfactory).delete_prefix(ROOT) << "\0" << Digest::SHA256.file(_1).digest }
    made = File.join(KEPT, "#{name}-#{key.hexdigest[0, 24]}")
    return made if File.directory?(made)

    FileUtils.mkdir_p(KEPT)
    File.open(File.join(KEPT, "#{name}.lock"), "w") do |lock|
      lock.flock(File::LOCK_EX)
      next if File.directory?(made)

      partial = "#{made}.partial"
      FileUtils.rm_rf(partial)
      yield partial
      File.rename(partial, made)
      others = Dir[File.join(KEPT, "#{name}-*")].select { File.directory?(_1) } - [made]
      others.sort_by { File.mtime(_1) }.reverse.drop(MOST - 1).each { FileUtils.rm_rf(_1) }
    end
    made
  end

  # A switch of the caller's changes no facts that the tests share.
  def self.run(dir, command)
    plain = ENV.keys.grep(/\ASIGFACTORY_/).to_h { [_1, nil] }.merge("SIGFACTORY_ALLOW_BOOT" => "1")
    output, status = Open3.capture2e(plain, RbConfig.ruby, "-I", File.join(sigfactory, "lib"), File.join(sigfactory, "exe/sigfactory"), command, chdir: dir)
    raise "sigfactory #{command} failed in the shop:\n#{output}" unless status.success?
  end
end
