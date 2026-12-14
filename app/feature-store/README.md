# Feature Store

## Purpose

This folder stores future feature store assets for Lumina Rec.

## Target Tool

Feast.

## Planned Feature Groups

| Feature Group | Purpose |
|---|---|
| user_features | User level behavior features |
| movie_features | Movie metadata and popularity features |
| interaction_features | User movie interaction features |
| recommendation_features | Model output and ranking features |

## Current Status

Placeholder only.

Feast config stub: `app/feature-store/feature_store.yaml`.

The current inference service loads model mappings and movie metadata from MLflow artifacts.