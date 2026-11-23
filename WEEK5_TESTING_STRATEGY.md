# ARDA Week 5 — Comprehensive Repository Audit & Testing Strategy

**Document Version:** 1.0.0  
**Phase:** Development Week 5 — Testing & Observability  
**Target Systems:**
1. `arda` — Go Backend & Distributed Orchestration Services
2. `arda-reliability-service` — Python Reliability Calibration & Vector Service
3. `arda-frontend` — React 19 / TypeScript Operations Console
4. `arda-platform` — Umbrella Workspace & Infrastructure Orchestration

---

## 1. Executive Summary

As ARDA enters Development Week 5 (*Testing and Observability*), this document establishes the formal audit baseline and testing strategy across all three platform repositories. 

The platform implements an enterprise governance architecture for autonomous AI agents, featuring HashiCorp Vault credential isolation (BYOK), Temporal workflow durability, non-parametric reliability gating via PostgreSQL `pgvector`, and human-in-the-loop (HITL) active learning over Redpanda. 

To guarantee determinism, security, and reliability under operational conditions, testing must validate strict multi-tenant boundaries, fail-closed safety behaviors, cryptographic signing, and cross-service contracts.

---

## 2. Repository Audit Findings

### 2.1 Audit Summary Matrix

| Repository | Tech Stack | Existing Tests | Build / Test Command | Docker Infra | Logging | Metrics | Tracing | Working Tree Status | Incomplete Areas / Gaps |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`arda`** (Go Backend) | Go 1.27.1, Gin, gRPC, GORM, Temporal SDK, Vault KV v2 | 26 test files across `pkg/` and `services/` | `go test ./...` | `postgres:16`, `vault:1.15`, `temporal:1.24`, `temporal-ui:2.26` | Go standard `log.Printf` + custom HTTP middleware | None (no Prometheus exporter) | None (no OpenTelemetry) | Clean (`main` @ `2745c04`) | `services/gateway/auth` (0% cov), `services/gateway/ratelimit` (0% cov), `services/gateway/http` (0% cov); live DB/Redpanda dependency in store tests |
| **`arda-reliability-service`** (Python) | Python 3.15, FastAPI, gRPC, pgvector, SQLAlchemy, SentenceTransformers, Redpanda | 15 test files in `tests/` (222 tests total: 218 pass, 3 skip, 1 fail) | `pytest --cov=arda_reliability_service` | `pgvector/pgvector:pg16`, `redpanda:v24.1.8` | Standard `logging` module (`INFO`) | In-memory `ConsumerMetrics` class only | None | Clean (`main` @ `bc6f64e`) | Missing `pytest-mock`; `test_hnsw_verification` fails if DB is unseeded; fixtures tightly coupled to live container state |
| **`arda-frontend`** (Console) | React 19.3.1, Vite 8.3.6, TypeScript, TanStack Query v5, Zustand v5, Tailwind | **0 test files** | `npm run build`, `npm run lint` (`oxlint`) | Proxied via Vite dev server | Console output in ErrorBoundary / WebSocket hook | None | None | Clean (`main` @ `f69fb6f`) | **No test framework installed** (no Vitest, RTL, or Jest); zero automated test coverage across UI, router guards, and auth stores |
| **`arda-platform`** (Umbrella) | Bash orchestrator, Docker Compose | Orchestration validation scripts | `./run-arda.sh status` | Unified multi-compose runtime (`.arda-runtime`) | File logs in `.arda-runtime/logs/` | None | None | Clean (`main` @ `c9f193a`) | E2E cross-repo testing automated script missing |

---

### 2.2 Detailed Repository Breakdown

#### A. Go Backend (`arda`)
- **Directory Structure & Architecture:**
  - `cmd/`: Microservice binaries — `gateway` (HTTP API ingress, WS hub), `registry` (agent & version metadata), `execution` (dispatch), `review` (HITL case state), `worker` (Temporal activity/workflow worker), `mcp-server` (simulated tools), `admin` (superadmin governance CLI), `workflow` (CLI trigger).
  - `pkg/`: Shared domain and infrastructure libraries:
    - `agentruntime`: LLM executor, bounded agent execution loop, prompt templating, multi-provider adapters (OpenAI, Gemini, Anthropic), mock provider.
    - `temporal`: Temporal client, workflow definitions (`AgentExecutionWorkflow`, `HumanReviewWorkflow`, `NoopWorkflow`), activity definitions (`ExecuteLLMActivity`, `RouteToolCallActivity`, `ReliabilityGateActivity`, `RecordAuditEventActivity`, `CreateReviewCaseActivity`).
    - `toolgateway`: Policy enforcement engine, deterministic guardrails (destructive action blocks, regex, RBAC, argument validation).
    - `vault`: HashiCorp Vault KV v2 client for tenant BYOK secret storage and encryption.
    - `database`, `mailer`, `mcp`, `platformconfig`, `jsonschema`.
  - `services/`: Core microservice domain logic (`gateway`, `registry`, `execution`, `review`).
- **Existing Coverage & Test Status:**
  - High coverage: `services/registry` (100%), `pkg/jsonschema` (81.3%), `services/execution` (79.6%), `services/review/events` (79.7%), `services/review/service` (76.9%), `pkg/mailer` (73.2%), `pkg/vault` (72.4%), `pkg/agentruntime` (71.3%).
  - Moderate coverage: `services/gateway/ws` (64.6%), `pkg/mcp` (63.1%), `services/registry/grpc` (60.1%), `pkg/toolgateway` (59.5%), `services/registry/service` (55.5%), `services/review/grpc` (52.8%), `pkg/database` (51.9%), `services/registry/domain` (50.0%), `pkg/temporal` (46.5%), `pkg/platformconfig` (45.6%), `services/gateway/credentials` (43.2%), `services/gateway` (39.2%).
  - Zero/Low coverage:
    - `services/gateway/auth`: **0.0%** (Critical security boundary: JWT verification, RBAC role extraction, tenant context injection).
    - `services/gateway/ratelimit`: **0.0%** (Token-bucket rate limiting).
    - `services/gateway/http`: **0.0%** (HTTP handlers, middleware chains).
    - `services/review/domain`: **0.0%**.
    - `cmd/*`: **0.0%**.
  - All existing Go tests execute and pass in CI/local runs (`PASS ok`).
  - `gen/go/arda/v1/interop_test.go` skips `TestReliabilityGateInterop` when `ARDA_RELIABILITY_ADDR` is not provided.
- **Architectural Note on Redis:**
  - Redis is currently not in `go.mod` or Docker Compose. Rate limiting is implemented using in-memory token buckets (`golang.org/x/time/rate`), event streaming uses Redpanda/Kafka, and sessions rely on stateless JWTs.
  - Testing strategy will address current PostgreSQL + in-memory implementations and provide isolation boundaries if Redis is introduced for distributed caching or distributed rate limiting.

#### B. Python Reliability Service (`arda-reliability-service`)
- **Directory Structure & Architecture:**
  - Clean Domain-Driven Design (DDD) & Hexagonal Architecture:
    - `domain/`: Value objects (`ReliabilityScore`, `GateDecision`), Entities (`ReferenceExample`, `HumanFeedbackEvent`), Scoring engine (`Agreement`, `EvidenceDensity`, `PrecedentCoverage`), Confidence calibration (`TemperatureScaling`, `PlattScaling`, `BrierScore`).
    - `application/`: Ports and Use Cases (`EvaluateReliabilityUseCase`, `IngestHumanFeedbackUseCase`, `RetrieveReferenceExamplesUseCase`, `IngestReferenceExamplesUseCase`).
    - `infrastructure/`: Database (`pgvector` HNSW cosine similarity, asyncpg, SQLAlchemy), Embedding (`sentence-transformers` with `bge-small-en-v1.5`), gRPC (`ReliabilityGateHandler`), Messaging (`RedpandaFeedbackConsumer`, HMAC-SHA256 authorizer).
- **Existing Coverage & Test Status:**
  - Statement coverage: **89%** (1824 total statements, 194 missed).
  - Test results: **218 passed, 3 skipped, 1 failed** in 19.7s.
  - Failure cause: `tests/test_hnsw_verification.py::TestHnswVerification::test_benchmark_dataset_separation` expects exactly 100 synthetic seed records in table `reference_examples`. When executed against a clean database or without running `scripts/ingest_seed_examples.py`, the test fails (`0 == 100`).
  - Gaps:
    - Missing `pytest-mock` in `pyproject.toml` dev dependencies.
    - Tests mix unit-level logic with live database expectations without isolated setup/teardown fixtures.
    - Fast, hermetic unit tests for scoring and calibration should not require PostgreSQL container startup.

#### C. React Frontend Console (`arda-frontend`)
- **Directory Structure & Architecture:**
  - Modern React 19 SPA built with Vite 8, TypeScript, Tailwind CSS, TanStack Query v5, Zustand v5, and React Router v7.
  - Feature-sliced structure: `features/auth`, `features/platform`, `features/runs`, `features/audit`, `features/agents`, `features/organization`, `features/reviews`, `features/resilience`.
  - Shared infrastructure: `services/api.ts` (Axios interceptor injecting Bearer JWT and `X-Tenant-ID`), `app/router/guards.tsx` (`ProtectedRoute`, `RoleGuard`).
- **Existing Testing Infrastructure Status:**
  - **No test framework configured**: Zero test files exist in `src/`. `package.json` contains no test dependencies (`vitest`, `@testing-library/react`, `jest` are all absent).
  - Only `oxlint` is installed for static linting.
  - Evaluation of Framework Options:
    - **Vitest + React Testing Library (Recommended)**: Seamless ESM compatibility with Vite 8 and React 19, reuses `vite.config.ts` path aliases (`@/`), supports fast in-memory jsdom execution, and avoids complex Babel/CJS transform issues inherent to Jest with React 19.
    - **Jest (Not Recommended)**: Requires separate Babel/ts-jest pipeline, struggles with native ESM in Vite projects, and has friction with React 19 types.

---

## 3. Critical Business Paths & Security Boundaries

The testing strategy must prioritize the following mission-critical operational paths and security boundaries:

```mermaid
flowchart TD
    subgraph Client["Frontend Ingress & Security"]
        UI["React Operations Console"] -->|JWT + X-Tenant-ID| GW["API Gateway (Gin)"]
        GW -->|Verify JWT & RBAC| AuthMW["Auth & Role Guard"]
        GW -->|Check Rate Limit| RL["Token Bucket Rate Limiter"]
    end

    subgraph Core["Execution & Gating Loop"]
        GW -->|Dispatch Run| Exec["Execution Service"]
        Exec -->|Start Workflow| TempWf["Temporal Workflow (AgentExecutionWorkflow)"]
        TempWf -->|Execute Activity| Worker["Temporal Worker"]
        Worker -->|Step 1: Gate Request| RelSvc["Reliability Service (:50053)"]
        Worker -->|Step 2: Tool Call| ToolGW["Tool Gateway"]
        ToolGW -->|Guardrails & Validation| MCP["MCP Tool Servers"]
    end

    subgraph Escalation["Human-in-the-Loop Active Learning"]
        RelSvc -->|GATE_OUTCOME_REVIEW_REQUIRED| FailClosed["Fail-Closed: Halt Autonomous Loop"]
        FailClosed --> CreateCase["Create Review Case in PostgreSQL"]
        CreateCase --> ReviewUI["Reviewer Resolves in Frontend"]
        ReviewUI --> ResolveAPI["POST /api/v1/reviews/:id/resolve"]
        ResolveAPI --> Outbox["Write review_outbox Record"]
        Outbox --> Relay["Outbox Relay (HMAC-SHA256 Sign)"]
        Relay -->|Topic: arda.human-resolutions.v1| Redpanda["Redpanda Stream"]
        Redpanda --> Consumer["RedpandaFeedbackConsumer"]
        Consumer --> VerifyHMAC["Verify HMAC Signature"]
        VerifyHMAC --> IngestVec["Embed & Store in pgvector (HNSW)"]
    end
```

### Critical Paths:
1. **Autonomous Execution Loop with Fail-Closed Gating**:
   - Agent proposes an action.
   - Reliability service evaluates Agreement, Evidence Density, and Precedent Coverage.
   - If confidence < threshold or outcome is `REVIEW_REQUIRED`, execution **fails closed**, halts tool invocation, and triggers escalation.
2. **Human-in-the-Loop Review Resolution & Outbox Relay**:
   - Human reviewer approves or overrides an escalated decision.
   - Gateway records resolution transactionally alongside an outbox event.
   - Outbox relay signs the event with canonical HMAC-SHA256 and streams it to Redpanda.
3. **Active Learning Feedback Ingestion & Vector Indexing**:
   - Python consumer reads from Redpanda, verifies HMAC-SHA256, generates 384-d embedding via `bge-small-en-v1.5`, and inserts into PostgreSQL `reference_examples` with pgvector HNSW index.
   - Closes the active learning loop without model retraining.
4. **Tenant Credential Management (Vault BYOK)**:
   - Tenant admin registers API keys (OpenAI, Anthropic, Gemini).
   - Backend writes secrets to Vault path `secret/data/tenants/{tenant_id}/...`.
   - Zero plaintext credentials stored in PostgreSQL.

### Security-Sensitive Boundaries:
- **Tenant Context Leakage**: Ensuring every database query, vector search, WebSocket notification, and cache lookup strictly scopes to `tenant_id`.
- **Role-Based Access Control (RBAC)**: Validating that `super_admin`, `company_admin`, `agent_developer`, and `reviewer` roles cannot invoke endpoints outside their permission matrix.
- **HMAC Signature Tampering**: Preventing unauthenticated or modified feedback events from poisoning the vector reference database.
- **Tool Sandbox Guardrails**: Preventing unauthorized or destructive tool execution (e.g., dropping tables, unauthorized API calls) via `toolgateway`.

---

## 4. Proposed Testing Strategy & Architecture

### 4.1 Go Backend Testing Strategy (`arda`)

```
arda/
├── pkg/
│   ├── agentruntime/       # Unit tests (Mock LLM, bounded loop, adapters)
│   ├── temporal/           # Workflow & Activity unit tests (Temporal TestSuite)
│   ├── toolgateway/        # Guardrail unit tests & policy benchmarks
│   ├── vault/              # Vault KV client tests (mock & docker integration)
│   └── database/           # DB connection & transaction rollback tests
├── services/
│   ├── gateway/
│   │   ├── auth/           # Unit tests for JWT & RBAC (NEW: critical gap)
│   │   ├── ratelimit/      # Unit tests for token bucket (NEW: critical gap)
│   │   ├── http/           # Gin router & handler tests (NEW: httptest)
│   │   └── ws/             # WebSocket hub & tenant fanout tests
│   ├── registry/           # Agent CRUD & version immutability tests
│   ├── execution/          # Workflow ID collision & submission tests
│   └── review/             # HITL state machine & HMAC canonical signer tests
└── test/
    └── integration/        # Service boundary & DB integration tests (//go:build integration)
```

1. **Standard `testing` & `testify` Usage**:
   - `testify/assert` and `testify/require` for clean, readable assertions.
   - `testify/mock` for interface mocking (e.g., `ConfigProvider`, `LLMClient`, `EventProducer`).
2. **Temporal Workflow & Activity Testing**:
   - Utilize `go.temporal.io/sdk/testsuite` (`TestWorkflowEnvironment` and `TestActivityEnvironment`).
   - Run workflow tests completely in-memory without starting live Temporal server or Docker containers.
   - Mock long timers, test activity retry policies, signal handling (`ReviewCompletedSignal`), and compensation logic.
3. **PostgreSQL & Storage Layer Testing**:
   - **Unit level**: Use GORM mock drivers or repository interfaces.
   - **Integration level**: Use PostgreSQL transactional rollbacks (`tx := db.Begin(); defer tx.Rollback()`) so tests do not dirty shared test databases.
   - Introduce `//go:build integration` tags to decouple pure unit tests from tests requiring Docker infrastructure.
4. **Redis Testing Strategy**:
   - Currently, rate limiting is in-memory and messaging uses Redpanda.
   - Strategy: Define an abstract `RateLimiter` and `CacheStore` interface. If distributed Redis is introduced, provide `miniredis` for unit tests and a Redis container fixture for integration tests.

---

### 4.2 Python Reliability Service Testing Strategy (`arda-reliability-service`)

```
arda-reliability-service/
├── tests/
│   ├── conftest.py         # Global pytest fixtures (DB session, mock embedder, sample events)
│   ├── unit/
│   │   ├── test_scoring_engine.py       # Pure mathematical scoring tests
│   │   ├── test_confidence_calibration.py # Calibration curve & Brier score tests
│   │   ├── test_gate_decision.py        # 6-stage gate logic tests
│   │   ├── test_authorizer.py           # HMAC-SHA256 signature verification tests
│   │   └── test_metrics.py              # ConsumerMetrics thread-safety tests
│   └── integration/
│       ├── test_pgvector_repository.py  # HNSW index cosine distance queries
│       ├── test_feedback_repository.py  # AsyncPG transactional persistence
│       ├── test_grpc_gate_handler.py    # gRPC server & handler contract tests
│       └── test_redpanda_consumer.py    # Consumer batching & idempotency tests
```

1. **Pytest Framework & Fixtures**:
   - Leverage `pytest.fixture(scope="function")` for isolated async SQLAlchemy sessions.
   - Implement `test_db_session` fixture with automatic table truncation or transactional savepoints.
   - Provide `mock_embedding_provider` fixture returning deterministic dummy vectors (avoiding loading heavy PyTorch models during fast unit tests).
2. **Mocking & Isolation**:
   - Add `pytest-mock` to dev dependencies.
   - Mock Redpanda consumer connections in unit tests to test dead-lettering, idempotency, and parsing without live Kafka.
3. **Coverage & Reporting**:
   - Maintain `pytest-cov` reporting with minimum target of **90%** branch coverage.
   - Exclude generated protobuf code (`infrastructure/grpc/generated/`) via `.coveragerc` or `pyproject.toml`.
4. **Fixing Existing Test Failures**:
   - Update `test_hnsw_verification.py` to ingest its required 100 test examples inside an isolated test fixture rather than assuming pre-existing persistent database state.

---

### 4.3 React Frontend Testing Strategy (`arda-frontend`)

```
arda-frontend/
├── src/
│   ├── app/
│   │   └── router/
│   │       └── __tests__/
│   │           └── guards.test.tsx      # ProtectedRoute & RoleGuard tests
│   ├── features/
│   │   ├── auth/
│   │   │   └── __tests__/
│   │   │       ├── authStore.test.ts    # Zustand login/logout/token storage
│   │   │       └── LoginForm.test.tsx   # Form validation & submission
│   │   ├── reviews/
│   │   │   └── __tests__/
│   │   │       ├── ReviewQueue.test.tsx # Queue table & filter tests
│   │   │       └── useReviewWS.test.ts  # WebSocket connection & event handling
│   │   └── agents/
│   │       └── __tests__/
│   │           └── AgentForm.test.tsx   # Zod schema & MCP tool configuration
│   └── services/
│       └── __tests__/
│           └── api.test.ts              # Axios interceptors (Auth header, Tenant ID, 401 redirect)
├── vitest.config.ts                     # Vitest configuration (jsdom, path alias)
└── src/test/
    ├── setup.ts                         # jest-dom matchers & cleanup
    └── test-utils.tsx                   # QueryClient & MemoryRouter test wrappers
```

1. **Framework Choice: Vitest + React Testing Library**:
   - Install `vitest`, `@testing-library/react`, `@testing-library/jest-dom`, `@testing-library/user-event`, and `jsdom`.
   - Native integration with Vite 8 and TypeScript without redundant compilation steps.
2. **Test Scope & Organization**:
   - **Unit Tests**:
     - `api.ts`: Test that `Authorization: Bearer <token>` and `X-Tenant-ID: <tenant>` are injected correctly, and 401 responses trigger local storage clearance and redirect.
     - `authStore.ts`: Test Zustand state transitions, persistence, and role checks (`hasRole`).
     - Zod schemas: Validation of agent registration inputs, MCP tool definitions, and email formats.
   - **Component & Interaction Tests**:
     - `RoleGuard`: Ensure unauthorized roles receive `ForbiddenPage` while authorized roles render child components.
     - `LoginForm` & `RegisterOrgForm`: Test form validation errors, disabled submit buttons during loading, and error toast display.
     - `ReviewQueuePage`: Test rendering of escalated review cases, filter switching, and approve/reject button action triggers.
   - **Mocking**:
     - Mock `localStorage` and `window.location`.
     - Mock API responses with Vitest mocks (`vi.spyOn` / `vi.mock`) or lightweight Axios interceptor mocking.

---

## 5. Required Dependencies & Configuration

### 5.1 Go Backend (`arda`)
Already has core testing libraries installed.
- Current dependencies:
  - `github.com/stretchr/testify v1.11.1` (installed)
  - `go.temporal.io/sdk v1.49.0` (installed, includes `testsuite`)
- Required enhancements:
  - Add build tags `//go:build integration` to separate slow live-service tests from CI unit test passes.

### 5.2 Python Reliability Service (`arda-reliability-service`)
- Dependencies to add under `[dependency-groups.dev]` in `pyproject.toml`:
  - `pytest-mock>=3.14.0` (standardizing mocking syntax)
- Configuration adjustments in `pyproject.toml`:
  ```toml
  [tool.pytest.ini_options]
  asyncio_mode = "auto"
  asyncio_default_fixture_loop_scope = "function"
  testpaths = ["tests"]
  pythonpath = ["src", "."]
  filterwarnings = [
      "ignore::DeprecationWarning",
  ]

  [tool.coverage.run]
  omit = [
      "src/arda_reliability_service/infrastructure/grpc/generated/*",
      "src/arda_reliability_service/__main__.py",
  ]
  ```

### 5.3 React Frontend (`arda-frontend`)
- Dependencies to install under `devDependencies` in `package.json`:
  - `vitest@^2.1.0`
  - `@testing-library/react@^16.0.0`
  - `@testing-library/jest-dom@^6.6.0`
  - `@testing-library/user-event@^14.5.0`
  - `jsdom@^25.0.0`
- New configuration file `vitest.config.ts`:
  ```typescript
  import { defineConfig, mergeConfig } from 'vitest/config';
  import viteConfig from './vite.config';

  export default mergeConfig(
    viteConfig,
    defineConfig({
      test: {
        globals: true,
        environment: 'jsdom',
        setupFiles: './src/test/setup.ts',
        include: ['src/**/*.{test,spec}.{ts,tsx}'],
        coverage: {
          provider: 'v8',
          reporter: ['text', 'json', 'html'],
          exclude: ['node_modules/', 'src/test/'],
        },
      },
    })
  );
  ```

---

## 6. Recommended Implementation Order (Phased Roadmap)

To maximize reliability gains and de-risk development, tests should be implemented in four sequential phases:

```mermaid
flowchart LR
    P1["Phase 1: Security & Gate Boundaries"] --> P2["Phase 2: Frontend Test Harness & Auth"]
    P2 --> P3["Phase 3: Python Service Isolation"]
    P3 --> P4["Phase 4: Temporal & End-to-End Workflows"]
```

### Phase 1: Security & Gate Boundaries (P0 — Immediate)
- **Go Backend (`arda`)**:
  - Implement comprehensive unit tests for `services/gateway/auth` (JWT verification, claims extraction, role permissions, expired token rejection).
  - Implement unit tests for `services/gateway/ratelimit` (token bucket replenishment, burst tolerance, multi-tenant quota separation).
  - Implement unit tests for `services/gateway/http` handlers using `net/http/httptest`.
- **Target**: Close 0% coverage gap on critical gateway ingress security.

### Phase 2: Frontend Test Harness Bootstrap (P0 — Immediate)
- **React Frontend (`arda-frontend`)**:
  - Configure Vitest, JSDOM, and React Testing Library in `package.json` and `vitest.config.ts`.
  - Create `src/test/setup.ts` and test wrapper utilities (QueryClient + MemoryRouter).
  - Implement unit tests for `api.ts` (Bearer token & `X-Tenant-ID` header injection, 401 eviction).
  - Implement tests for `app/router/guards.tsx` (`ProtectedRoute`, `RoleGuard` RBAC enforcement).
  - Implement tests for `features/auth/authStore.ts`.
- **Target**: Establish the missing frontend test harness and protect role routing.

### Phase 3: Python Reliability Service Isolation (P1 — High Priority)
- **Reliability Service (`arda-reliability-service`)**:
  - Add `pytest-mock` to dev dependencies.
  - Refactor `tests/test_hnsw_verification.py` to seed its own temporary fixture data so tests pass on a fresh database.
  - Introduce mock embedding fixtures in unit tests to eliminate heavy model inference overhead.
  - Add isolated test fixtures for database sessions with automatic cleanup.
- **Target**: Achieve 100% test pass rate on clean databases and sub-5s unit test execution.

### Phase 4: Temporal Workflows & End-to-End Integration (P1 — High Priority)
- **Go Backend & Platform**:
  - Expand Temporal unit tests in `pkg/temporal/workflow_test.go` to cover full compensation paths and activity failure handling.
  - Implement live gRPC interop test between Go client and Python reliability service (`gen/go/arda/v1/interop_test.go`).
  - Add Outbox-to-Redpanda end-to-end integration test validating the HMAC canonical signature across language boundaries.
- **Target**: Validate distributed durability, cross-language contracts, and human-in-the-loop active learning loop.

---

## 7. Conclusion

By executing this testing strategy, the ARDA platform will secure its perimeter (gateway authentication and RBAC), establish verifiable determinism across its agent execution loop, and ensure seamless active learning between the Go backend, Python reliability engine, and React operations console.
