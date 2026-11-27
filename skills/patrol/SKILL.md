---
name: patrol
description: "Maintainer bot이 감시 대상 저장소를 순찰해 컨벤션 위반·일관성 어긋남을 찾아 보고한다. 지난 순찰 이후 main에 들어온 변경분(diff)이나 순번이 돌아온 파일 묶음(sweep)을 읽기 전용으로 점검하고, 검증을 통과한 finding만 보고한다. 트리거 — \"/patrol\", \"순찰\", \"컨벤션 점검 돌려줘\"."
argument-hint: "<저장소 이름> [sweep]   (예: /patrol 29-nestjs-app, /patrol 28-k8s sweep)"
---

# Patrol

인자: `$ARGUMENTS`

이 skill은 **읽기 전용**입니다. 대상 저장소의 checkout, 브랜치, 원격 저장소를 바꾸지 않고, PR·issue·댓글도 만들지 않습니다. 결과는 이 대화에 보고합니다.

## 저장소 프로필

경로 앞부분은 모두 `~/02-project/02-squareknot/01-source/`입니다. 표에 없는 이름이 들어오면 바로 중단하고 그 사실을 보고합니다.

| 이름 | 기준 문서(`truth`) | sweep 단위 |
|---|---|---|
| `29-nestjs-app` | `AGENTS.md`, `docs/conventions.md`, `docs/architecture.md`, `docs/exemplars.md` | `apps packages` |
| `38-frontend` | `AGENTS.md`, `docs/conventions.md`, `docs/api-errors.md` | `apps packages` |
| `27-infra` | `README.md`, `docs/`, `~/.claude/skills/terraform/SKILL.md` | `modules environments shared` |
| `28-k8s` | `CLAUDE.md`, `manifests/CLAUDE.md`, `bootstrap/CLAUDE.md`, `~/.claude/skills/eks/SKILL.md` | `manifests argocd-apps argocd-projects` |

제외할 경로는 다음 정규식으로 거릅니다.

```
(^|/)(dist|node_modules|migrations|drizzle|graphify-out|\.terraform)/|\.gen\.|\.d\.ts$|lock|\.snap$|\.(png|jpe?g|svg|ico|json|md)$
```

## 절차

`R`은 저장소 경로, `S`는 `~/.claude/maintainer/<이름>`, `W`는 `${TMPDIR}maintainer-<이름>`입니다.

1. **기준점 갱신**: `git -C R fetch -q origin main`을 실행하고 `HEAD=$(git -C R rev-parse origin/main)`를 구합니다. `S`가 없으면 만듭니다.
2. **범위 결정**
   - **diff 모드(기본)**: `S/last-sha`를 기준점으로 씁니다. 파일이 없으면 `git -C R rev-list -1 --before='7 days ago' origin/main`을 기준점으로 삼습니다. 대상은 `git -C R log --invert-grep --grep='image tag to' --name-only --format= <기준점>..HEAD`에 나온 파일 중 제외 정규식에 걸리지 않고 HEAD에 남아 있는 파일입니다. 대상이 없으면 `S/last-sha`에 HEAD를 쓰고 "변경 없음"으로 끝냅니다.
   - **sweep 모드**: sweep 단위 디렉터리에서 `git -C R ls-tree -r --name-only HEAD -- <단위>`로 파일 목록을 만들고, 제외 정규식으로 거른 뒤 경로순으로 정렬해 40개씩 묶습니다. `n=$(cat S/rotation 2>/dev/null || echo 0)`이면 `n % 묶음 수`번째 묶음이 이번 대상입니다.
   - diff 모드에서 대상이 40개를 넘으면 변경 줄 수가 많은 순서로 40개만 점검하고, 나머지 개수를 보고서에 적습니다.
3. **worktree 준비**: `W`가 남아 있으면 `git -C R worktree remove --force W`로 지운 뒤, `git -C R worktree add --detach W HEAD`를 실행합니다. 의존성은 설치하지 않습니다.
4. **찾기**: `convention-auditor` agent를 `mode: find`로 호출합니다. `root: W`, 프로필의 `truth`, 대상 파일 목록을 넘기고, diff 모드에서는 `git -C R diff <기준점>..HEAD -- <대상 파일>`도 함께 넘깁니다. 대상이 20개를 넘으면 20개씩 나눠 병렬로 호출합니다.
5. **반증**: 찾은 finding이 있으면 **새로운** `convention-auditor`를 `mode: refute`로 호출하고 finding 전체를 넘깁니다. `CONFIRMED`만 남깁니다.
6. **중복 제거**: fingerprint는 `rule|file|symbol`입니다. `S/ledger.jsonl`이나 `S/suppress.jsonl`에 같은 fingerprint가 있으면 버립니다.
7. **기록**: 남은 finding을 `{"fp","date","mode","head",...finding}` 형태로 한 줄씩 `S/ledger.jsonl`에 추가합니다. diff 모드는 `S/last-sha`에 HEAD를, sweep 모드는 `S/rotation`에 `n+1`을 씁니다.
8. **정리**: `git -C R worktree remove --force W`를 실행합니다. 중간 단계가 실패해도 이 단계는 반드시 실행합니다. 이때는 7단계를 건너뛰어 다음 순찰이 같은 범위를 다시 보게 합니다.
9. **보고**: 아래 형식으로 이 대화에 보고합니다.

## 보고 형식

```
## 🔍 <이름> 순찰 — <diff: 기준점 7자..HEAD 7자 | sweep: 묶음 k/N>

점검 파일 N개 · 위반 a건 · 어긋남 b건 · 반증으로 제외 c건 · 이미 보고됨 d건

### 위반 (violation)
1. `<file>:<lines>` · <rule> · <작성자>
   - 문제: <problem>
   - 맞추는 방법: <fix> (모범: `<exemplar>`)
   - fp: `<fingerprint>`

### 어긋남 (drift)
...
```

- 작성자는 diff 모드에서 `git -C R log -1 --format=%an <기준점>..HEAD -- <file>`로 구합니다. sweep 모드에서는 생략합니다.
- 위반과 어긋남을 합쳐 최대 10건까지 적고, 나머지는 개수만 적습니다. 위반을 먼저 적습니다.
- finding이 없으면 첫 두 줄만 보고합니다.

## 피드백

이 대화에서 사용자가 finding에 반응하면 다음처럼 처리합니다.

- "무시", "의도한 것", "오탐"처럼 거절하는 답: 해당 fingerprint와 사유를 `{"fp","date","reason"}` 형태로 `S/suppress.jsonl`에 추가합니다.
- 같은 규칙이 suppress에 3번 이상 쌓이면, 기준 문서의 해당 조항이 모호하다는 뜻일 수 있습니다. 조항 문구를 어떻게 고칠지 제안만 하고, 문서는 직접 고치지 않습니다.
