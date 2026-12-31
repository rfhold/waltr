default:
    @just --list

ci platform:
    bash packaging/ci.sh {{ quote(platform) }}
