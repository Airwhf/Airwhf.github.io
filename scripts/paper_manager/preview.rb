# frozen_string_literal: true
require 'open3'
require 'rbconfig'
require 'securerandom'
require 'fileutils'

module PaperManager
  class Preview
    def initialize(root, state_dir)
      @root, @state_dir = root, state_dir
      @mutex = Mutex.new
      @requested = 0
      @completed = 0
      @state = 'idle'
      @directory = nil
      @previous = nil
    end

    def request
      @mutex.synchronize do
        @requested += 1
        unless @worker&.alive?
          @state = 'building'
          @worker = Thread.new { run }
        end
        @requested
      end
    end

    def status
      @mutex.synchronize { {state: @state, requested: @requested, completed: @completed, message: @message, available: !@directory.nil?} }
    end

    def directory
      @mutex.synchronize { @directory }
    end

    def run
      loop do
        generation = @mutex.synchronize { @state = 'building'; @message = nil; @requested }
        target = File.join(@state_dir, "preview-#{SecureRandom.hex(8)}")
        output, process = Open3.capture2e(RbConfig.ruby, Gem.bin_path('jekyll', 'jekyll'), 'build', '--strict_front_matter', '--safe', '--destination', target, chdir: @root)
        @mutex.synchronize do
          @completed = generation
          if process.success?
            obsolete = @previous
            @previous = @directory
            @directory = target
            @state = 'ready'
            remove_build(obsolete)
          else
            @state = 'error'
            @message = output.lines.reject { |line| line.include?('warning:') }.last(18).join[0, 4000]
            remove_build(target)
          end
          if @requested == generation
            @worker = nil
            return
          end
        end
      end
    rescue StandardError => e
      @mutex.synchronize { @state = 'error'; @message = e.message; @worker = nil }
    end

    def remove_build(directory)
      return unless directory && File.dirname(directory) == @state_dir && File.basename(directory).match?(/\Apreview-[a-f0-9]{16}\z/) && !File.symlink?(directory)
      FileUtils.rm_rf(directory)
    end
  end
end
