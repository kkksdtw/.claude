---
name: orchestrate
argument-hint: "[--fast] [--gated] [--main] <요구사항> | --only <start|review|impl|done|cleanup>"
disable-model-invocation: true
description: Full orchestrated workflow. Requirements → workspace → plan → expert review → implement → verify → ship (commit/PR). Use --fast to skip expert review and collapse verification into a single pass.
---

# Orchestrate Workflow

요구사항 → workspace → 플랜 → 플랜 리뷰 → 구현 → 검증 → ship(commit/PR)을 한 세션에서 이어서 실행한다.

## Design Principles

이 파이프라인의 목표는 **재작업 없이 한 번에 통과하는 것**이다. phase 파일의 세부 규칙은 아래 네 원칙에서 나온다. 규칙이 상황에 맞지 않으면 원칙을 기준으로 판단한다.

1. **틀린 것은 만든 자리에서 잡는다.** 구현 워커는 자기 검증 명령을 통과시킨 뒤에만 보고한다. 통합 검증과 코드 리뷰는 워커가 볼 수 없는 것(워커 간 접점, 전체 테스트, 요구사항 누락)을 잡는 자리다.
2. **병렬 워커의 접점은 먼저 고정한다.** 둘 이상의 워커가 공유하는 타입·DTO·인터페이스는 선행 phase에서 확정하고, 이후 워커는 읽기 전용으로 받는다. 파일 소유권만 나누면 접점이 어긋난다.
3. **워커에게 의도를 준다.** 작업 항목만이 아니라 목표·비목표·수락 예시를 전달한다. 의도를 모르는 워커는 애매한 지점에서 추측한다.
4. **새로 만드는 것은 플랜이 선언한다.** 공용 함수·helper·추상화·의존성은 플랜의 New Surface에 적힌 것만 만든다. 워커가 자기 판단으로 새 방식을 도입하면 프로젝트의 관례가 하나 더 늘어나고, 그것은 전부 사람이 검수해야 하는 대상이 된다. 프레임워크와 기존 코드가 이미 제공하는 방법이 있으면 그것을 쓴다.

sub-agent에는 이 세션의 컨텍스트가 전달되지 않는다. 워커가 알아야 하는 것(`techStack`·`commands`·`patternAnchors`·`conventionsFile`·플랜)은 state JSON과 플랜 파일에 기록하고 프롬프트로 넘긴다.

## Modes

플래그 세 개가 서로 독립된 세 축을 정한다. start phase에서 확정해 state에 기록한다.

| 플래그 | 축 | state 값 | 의미 |
|--------|----|----------|------|
| `--main` | workspace | `main` / `worktree`(기본) | 어디서 개발하고 어디까지 ship하는가 |
| `--fast` | speed | `fast` / `normal`(기본) | 어떤 단계를 실행하는가 |
| `--gated` | autonomy | `gated` / `auto`(기본) | 게이트를 누가 통과시키는가 |

### Workspace

| | worktree (기본) | main (`--main`) |
|---|---|---|
| 개발 위치 | gtr worktree. 이미 linked worktree 안에서 실행했으면 새로 만들지 않고 그 worktree와 현재 브랜치를 채택한다 (`worktreeCreated = false`, cleanup이 삭제하지 않음) | 현재 체크아웃 |
| 브랜치 | 생성: `{identifier}` / 채택: 현재 브랜치 | 현재 브랜치 그대로 |
| 마무리 | commit → push → PR 생성 | commit까지. push는 사용자가 직접 한다 |
| autonomy | `auto` 가능 | 항상 `gated` |

- main 모드가 항상 `gated`인 이유: main/master에 직접 커밋될 수 있어 자율 커밋을 허용하지 않는다 ([safety.md](../../rules/devops/safety.md) §4).
- gtr은 Git subcommand라서 `git gtr new <branch>` 형태로 실행한다. `gtr new`는 command not found가 된다. gtr이 없으면 worktree 생성 경로는 STOP하고 설치 또는 `--main`을 안내한다.

### Speed

| 단계 | normal | fast |
|------|--------|------|
| 요구사항 Q&A | 최대 2라운드 | 최대 1라운드 |
| 플랜 문서 | 전체 섹션 | Affected Layers 생략 |
| review phase | 비평가 + 해당 렌즈, 수정 루프 2회 | 실행하지 않음 (`gates.review = "skipped"`) |
| impl 통합 검증 | lint + build + test | 생략. done에서 1회 실행 |
| done 코드 리뷰 수정 루프 | 2회 | 1회 |
| 커밋 | 논리 단위 최대 4개 | 단일 커밋 |

fast는 검토 단계를 줄일 뿐 판단 기준을 낮추지 않는다. 아래는 fast에서도 그대로다.

- 워커의 자기 검증 (원칙 1)
- done phase의 검증 1회와 코드 리뷰 네 리뷰어: review phase가 없으므로 이것이 유일한 안전망이다
- [Escalation](#escalation) 조건 전부
- [테스트 DB 격리](references/test-db-isolation.md) 프로토콜 전체

### Autonomy

| 지점 | `auto` | `gated` |
|------|--------|---------|
| Gate 1 (플랜) · Gate 2 (리뷰) · Gate 3 (ship) | 발화 없이 통과한다. [Escalation](#escalation)에 해당할 때만 멈춘다 | 요약을 출력하고 AskUserQuestion으로 승인받는다 |
| MEDIUM/LOW findings | 발화 없이 진행하고 완료 보고에 합산한다 | 보고 후 진행 여부를 확인한다 |
| phase 경계 | 바로 다음 phase로 간다 | 다음 phase 파일을 읽기 전에 `/compact`를 요청하고 기다린다 (사용자가 건너뛰겠다고 하면 생략) |

`auto`에서는 "플랜 승인할까요?", "PR 만들까요?" 같은 확인을 묻지 않는다.

## Escalation

`auto`에서도 아래에 해당하면 멈추고 AskUserQuestion으로 판단을 받는다. 무리하게 추론해 진행하지 않고, 답을 반영한 뒤 자율 진행을 재개한다.

1. **요구사항 애매성**: 필수 스펙이 없거나 해석이 갈리고, 그 차이가 구현을 실질적으로 바꾼다.
2. **데이터 손실·비가역 변경**: 파괴적 마이그레이션, 기존 데이터 삭제·덮어쓰기, 되돌리기 어려운 외부 부수효과. 로컬 격리 테스트 DB에 대한 마이그레이션·DDL은 예외로 자동 허용한다 (폐기용 임시 DB라 잃을 데이터가 없다). 원격 DB 대상 실행은 금지다. 로컬/원격 판정: [test-db-isolation.md](references/test-db-isolation.md).
3. **보안 민감 결정**: auth/authz 변경, 엔드포인트 공개 전환, 시크릿 취급, 권한 상승 경로.
4. **호환성 파괴**: 기존 소비자에 영향을 주는 API 계약·스키마 breaking change.
5. **스코프 급증**: 플랜이 요청 범위를 크게 벗어난다.
6. **자동 해소 한도 초과**: CRITICAL/HIGH findings나 검증 실패가 `attempts` 한도 안에 해소되지 않는다.

## Output Discipline

`auto`에서 작업지시자에게 보이는 텍스트는 세 시점에만 낸다.

1. **결정 요청**: Escalation으로 AskUserQuestion을 띄울 때. 질문만 읽어도 판단할 수 있게 맥락을 담는다.
2. **완료 보고**: done phase 마지막에 1회. 중간에 미뤄둔 정보(미해결 MEDIUM/LOW, fast로 생략한 단계 등)를 여기에 모은다.
3. **STOP**: 자동 진행이 불가능해 중단할 때. 원인과 다음 행동을 알린다.

게이트 통과 요약, phase 전환 안내, 검증 통과 보고, 에이전트 수 나열은 내지 않는다. `gated`에서는 각 게이트의 요약과 승인 요청만 낸다. Workflow의 progress 표시와 Task 진행 상태는 하니스 UI이므로 대상이 아니다.

## State

워크플로우는 workPath의 `plans/`에 두 파일을 둔다. 메타데이터이므로 커밋하지 않는다.

| 파일 | 용도 |
|------|------|
| `plans/{identifier}.md` | 사람과 워커가 읽는 플랜 |
| `plans/{identifier}.state.json` | 머신 상태. 스키마: [start.md](phases/start.md#state-json) |

- 경로·모드 같은 메타데이터는 state에서만 읽는다. 플랜 markdown을 파싱해 얻지 않는다.
- phase 파일의 "기록"은 state를 Read → 해당 필드만 바꿈 → `updatedAt` 갱신 → Write를 뜻한다. timestamp는 `date -u +%Y-%m-%dT%H:%M:%SZ`로 만든다.
- `attempts` 카운터는 state에 남으므로 세션이 끊겨도 한도가 유지된다.

### State Guard

review·impl·done은 시작할 때 아래를 순서대로 수행한다. 실패하면 중단하고 상황을 알린다.

1. Glob `plans/*.state.json`. 없으면 STOP("`/orchestrate --only start`를 먼저 실행하세요"), 여러 개면 identifier 목록을 보여주고 선택받는다.
2. state를 Read한다.
3. `workPath`가 존재하는지 확인하고 `cd {workPath}`. 없으면 STOP.
4. worktree 모드면 `git branch --show-current`가 `branchName`과 같은지 확인한다. 다르면 STOP.
5. `currentPhase`를 현재 phase로 기록한다.

### Retry Log

수정 루프(플랜 수정, 검증 실패 수정, 코드 리뷰 수정)를 한 번 돌 때마다 state의 `retries`에 한 항목을 추가한다. `attempts`는 통과하면 0으로 돌아가므로, 이 로그가 없으면 어디서 재작업이 났는지 남지 않는다.

```jsonc
{ "at": "planFix | implReport | implVerify | codeFix | doneVerify", "cause": "spec | anchor | convention | seam | logic | env", "note": "한 줄" }
```

| cause | 의미 |
|-------|------|
| `spec` | 요구사항·플랜이 모호했거나 틀렸다 |
| `anchor` | 참조 패턴이 없었거나 맞지 않아 기존 관례와 어긋났다 |
| `convention` | 기존 방법이 있는데 새 helper·wrapper를 만들었거나, 컨벤션 파일·기존 이름 형식을 따르지 않았다 |
| `seam` | 워커 간 접점 불일치 (타입·시그니처·등록 누락) |
| `logic` | 위에 해당하지 않는 구현 오류 |
| `env` | 의존성·DB·도구 등 환경 문제 |

done phase가 이 로그를 `~/.claude/orchestrate-runs.jsonl`에 한 줄로 남긴다. 같은 cause가 반복되면 그 원인을 만든 단계의 규칙을 고칠 근거가 된다.

## Conventions

프로젝트의 `docs/conventions.md`는 "이 일은 이 방법으로만 한다"를 적어 두는 파일이다. start가 경로를 state의 `conventionsFile`에 기록하고 (파일이 없으면 null), 플랜 작성, 플랜 비평가, 구현 워커, done의 컨벤션 렌즈가 이 파일을 읽는다.

```markdown
| 작업 | 유일한 방법 | 금지 예시 |
|------|-------------|-----------|
| 환경변수 읽기 | `ConfigService.getOrThrow` / `get` | 검증용 wrapper 함수 신설, config 모듈 밖의 `process.env` |
| repository 메서드 이름 | `find(id)`, `list()`, `byStatus()` | `findUserById`, `getAllUsers` |
```

- 워크플로우는 이 파일을 직접 고치지 않는다. 어떤 방법이 "유일한 방법"인지는 사용자가 확정한다. 컨벤션 렌즈가 잡아서 고친 일탈 중 파일에 행이 없는 것은 완료 보고에 추가할 행의 형태로 제안한다.
- 파일이 없어도 컨벤션 렌즈는 실행한다. 프레임워크와 기존 코드만으로 판단할 수 있는 일탈이 있다.
- lint 규칙으로 표현되는 행(특정 API 금지, import 경로 제한)은 lint로 옮기는 것이 더 강하다. 워커의 검증 명령이 lint를 실행하므로 워커가 만든 자리에서 고친다. 완료 보고의 제안에 lint로 옮길 수 있는지를 함께 적는다.

## Models

에이전트를 띄울 때 아래 모델을 호출마다 명시한다. 생략하면 에이전트 frontmatter나 메인 세션 모델이 적용되어 의도와 달라진다.

| 자리 | 모델 | 이유 |
|------|------|------|
| 플랜 비평가 (`architect`) | `fable` | 1회 호출에 출력이 짧고, 여기서 놓친 결함은 구현 전체의 재작업이 된다 |
| 플랜 리스크 렌즈 | `sonnet` | 관점이 좁다 |
| 구현 워커 | `sonnet` | 토큰을 가장 많이 쓰는 자리다. 메인 세션 모델을 상속하지 않게 한다 |
| 구현 워커 중 플랜이 지정한 것 | `fable` | 동시성·트랜잭션·금액 계산·권한 판정처럼 틀려도 테스트가 잡기 어려운 영역만 |
| `build-error-resolver` | `fable` | 메인 세션이 두 번 실패한 뒤에만 호출된다. 쉬운 에러는 이미 걸러진 상태다 |
| 코드 리뷰 `security-reviewer` | `opus` | 실제 코드의 취약점 탐지율 |
| 코드 리뷰 `code-reviewer` · ponytail 렌즈 · 컨벤션 렌즈 | `sonnet` | diff 전체를 읽어 입력 토큰이 많다 |

## Shared Procedures

### Verification Loop

impl의 통합 검증과 done의 검증이 같은 절차를 쓴다. 카운터만 다르다 (impl: `attempts.implVerify`, done: `attempts.doneVerify`).

1. `commands.lint` → `commands.build` → test 순서로 실행한다. `commands`에 값이 없으면 AskUserQuestion으로 명령을 묻는다.
2. test는 [test-db-isolation.md](references/test-db-isolation.md) 프로토콜로 실행한다. `testDatabase.name`이 있고 DB가 실제로 있으면 재사용하고, 없으면 프로토콜 1~6단계로 준비한다. `.env`를 Read하지 않는다.
3. 실패하면 카운터를 +1하고 [Retry Log](#retry-log)에 원인을 남긴 뒤 아래대로 처리하고 1부터 다시 실행한다.

| 카운터 | 처리 |
|--------|------|
| 1~2 | 에러를 분석해 직접 수정한다 |
| 3 | `build-error-resolver` 에이전트에 맡긴다 |
| 3 초과 | STOP. 에러 내용을 보고하고 수동 해결을 요청한다 |

4. 전부 통과하면 `verification`에 결과와 `lastRunAt`을 기록하고, `implVerifiedClean = true`, 카운터는 0으로 되돌린다.

`implVerifiedClean`은 "전체 검증을 통과했고 그 뒤로 코드를 편집하지 않았다"는 뜻이다. 검증 통과 후 코드를 편집하는 모든 단계는 이 값을 `false`로 되돌린다. 검증하지 않은 것을 통과로 기록하면 아무도 검증하지 않은 코드가 PR로 나간다.

### Findings Verification

리뷰어의 CRITICAL/HIGH는 수정 루프에 넣기 전에 메인 세션이 직접 확인한다. 검증 없이 수정하면 false positive가 수정 예산을 소모하고, 멀쩡한 플랜·코드를 고치다 새 결함을 만든다.

`evidence`가 가리키는 `file:line`을 Read로 확인한다. 지적 하나당 Read 1~2회로 끝내고 재리뷰를 띄우지 않는다.

| 확인 결과 | 처리 |
|-----------|------|
| 근거가 사실이고 실제로 충돌·실패가 성립한다 | 유지 → 수정 루프 |
| `evidence`가 없거나 틀렸거나 이미 처리된 사항이다 | MEDIUM으로 내린다 (완료 보고에 "미확인"으로 합산) |
| 보안·데이터 손실 지적인데 코드로 확증도 반증도 안 된다 | 유지. 이 영역은 의심만으로도 수정 대상이다 |

### Waiting for Agents

background 에이전트를 띄운 뒤에는 턴을 끝낸다. 완료되면 하니스가 다시 호출한다. `sleep`으로 기다리거나 state·산출물 파일을 반복 확인하지 않는다: background `sleep`은 완료가 곧 재호출이라 자가 웨이크업 루프가 된다 (실측: 타이머 5개가 겹쳐 40분간 반복). 완료 알림이 끝내 오지 않는 에이전트는 `run_in_background: false`로 한 번만 다시 실행하고, 그래도 결과가 없으면 STOP한다.

### Concurrency

모든 세션이 usage limit 하나를 공유하므로 동시에 진행하는 워크플로우는 2개까지다. 검사 절차: [start.md](phases/start.md#0-기존-워크플로우-확인).

## Pipeline

`/orchestrate`는 phase 파일을 순서대로 Read해 끝까지 수행하고, 게이트를 통과하면 바로 다음 파일로 넘어간다.

| 순서 | 파일 | 진입 조건 |
|------|------|-----------|
| 1 | `~/.claude/skills/orchestrate/phases/start.md` | 즉시 |
| 2 | `~/.claude/skills/orchestrate/phases/review.md` | Gate 1 통과. fast면 읽지 않고 건너뛴다 |
| 3 | `~/.claude/skills/orchestrate/phases/impl.md` | normal: Gate 2 통과 / fast: Gate 1 통과 |
| 4 | `~/.claude/skills/orchestrate/phases/done.md` | impl 완료 |

- 어느 phase에서든 STOP이 나면 워크플로우 전체를 멈추고 보고한다.
- `--only <phase>`는 해당 파일 하나만 수행하고 끝낸다. 재개에 필요한 것은 state에서 읽는다. 끝나면 다음에 실행할 `--only` 명령을 한 줄로 안내한다. state의 `currentPhase`가 이미 지난 phase를 다시 실행하려는 것이면 먼저 확인한다.
- `--only cleanup`은 파이프라인 밖의 단독 명령이다. 산출물(worktree, 브랜치, plan·state 파일, 테스트 DB)을 정리하며, 안전 조건을 모두 만족한 대상만 자동 삭제하고 나머지는 미리보기와 승인을 거친다: `~/.claude/skills/orchestrate/phases/cleanup.md`.

## Examples

```
/orchestrate add voucher notification                  # worktree + auto: 무인 진행 → PR
/orchestrate --gated add voucher                       # 게이트마다 승인
/orchestrate --main add dashboard page                 # 현재 체크아웃, 게이트 승인, commit까지
/orchestrate --fast fix typo in error message          # review 생략, 검증 1회, 단일 커밋
/orchestrate --fast --gated tweak button color         # 축은 서로 독립이라 조합된다
/orchestrate --only cleanup                            # 산출물 정리
```
