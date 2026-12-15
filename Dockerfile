# syntax=docker/dockerfile:1
# check=error=true

# This Dockerfile is designed for production, not development. Use with Kamal or build'n'run by hand:
# docker build -t grindin-station .
# docker run -d -p 80:80 -e RAILS_MASTER_KEY=<value from config/master.key> --name grindin-station grindin-station

# For a containerized dev environment, see Dev Containers: https://guides.rubyonrails.org/getting_started_with_devcontainer.html

# Make sure RUBY_VERSION matches the Ruby version in .ruby-version
ARG RUBY_VERSION=4.0.10
FROM docker.io/library/ruby:$RUBY_VERSION-slim AS base

# Rails app lives here
WORKDIR /rails

# Install base packages (libvips: avatar variants and the Discord bot's pictures; postgresql-client: dbconsole;
# fontconfig + DejaVu: a fallback for letters Sora and Manrope lack)
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y curl libjemalloc2 libyaml-dev libvips postgresql-client \
      fontconfig fonts-dejavu-core && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Sora and Manrope (SIL OFL, vendor/fonts/OFL.txt) for the pictures the Discord bot draws
COPY vendor/fonts/ /usr/local/share/fonts/grindin/
RUN fc-cache -f

# Set production environment
ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development"

# Throw-away build stage to reduce size of final image
FROM base AS build

# Install packages needed to build gems
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libpq-dev pkg-config nodejs npm && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# JS packages are build-time only: the Tailwind build imports flowbite/plugin from node_modules.
COPY package.json package-lock.json ./
RUN npm ci

# Install application gems
COPY Gemfile Gemfile.lock ./
RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    bundle exec bootsnap precompile --gemfile

# Copy application code
COPY . .

# Precompile bootsnap code for faster boot times
RUN bundle exec bootsnap precompile app/ lib/

# Precompiling assets for production without requiring secret RAILS_MASTER_KEY.
# tailwindcss-rails enhances assets:precompile with tailwindcss:build, so the CSS is built here,
# then node_modules is dropped so the runtime image ships neither node_modules nor a Tailwind build step.
RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile && \
    rm -rf node_modules

# Final stage for app image
FROM base

# Links the ghcr.io package to the repository so the workflow's GITHUB_TOKEN can push it.
LABEL org.opencontainers.image.source="https://github.com/KAKAHPT/grindin-station"

# Copy built artifacts: gems, application
COPY --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --from=build /rails /rails

# Run and own only the runtime files as a non-root user for security
RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash && \
    chown -R rails:rails db log storage tmp
USER 1000:1000

# Entrypoint prepares the database.
ENTRYPOINT ["/rails/bin/docker-entrypoint"]

# Start server via Thruster by default, this can be overwritten at runtime
EXPOSE 80
CMD ["./bin/thrust", "./bin/rails", "server"]