# Changelog

## [1.9.0](https://github.com/johnstonmatt/lockin/compare/v1.8.0...v1.9.0) (2026-12-10)


### Features

* **history:** replay your last session instead of a calendar day ([0797d34](https://github.com/johnstonmatt/lockin/commit/0797d3456cf6b5395385288528ee2b96ac6c738b))


### Bug Fixes

* **backfill:** extend a finished session for work done after stopping it ([659ac12](https://github.com/johnstonmatt/lockin/commit/659ac12b0c223f49175f1123c315b6a81c435f18))

## [1.8.0](https://github.com/johnstonmatt/lockin/compare/v1.7.0...v1.8.0) (2026-12-10)


### Features

* **cli:** show and manage the week from lockin ([c91b423](https://github.com/johnstonmatt/lockin/commit/c91b4239fed128272113e1b16723dfc15fe6efb8))
* **history:** run weeks from Monday to Sunday ([f6905ed](https://github.com/johnstonmatt/lockin/commit/f6905eddd118e9f04914493fee742068208e9e5a))
* **history:** show the week's target and days off ([655421b](https://github.com/johnstonmatt/lockin/commit/655421b993aa7ccf03e5ac79227786f88ab90fca))
* **week:** save weeks with a weekly target and days off ([8baeb37](https://github.com/johnstonmatt/lockin/commit/8baeb372966e23e10235c325927068983fff22c7))
* **week:** start, end and take days off from Focus ([9490c8d](https://github.com/johnstonmatt/lockin/commit/9490c8db4a56b3e74de0d5ad3b6f0f01b22e6fcc))


### Bug Fixes

* **history:** chart each session against its own target ([c1f6133](https://github.com/johnstonmatt/lockin/commit/c1f61339b52255c5c3d50134c2f2802c6d23187a))


### Documentation

* describe weeks, days off and the week commands ([24b089a](https://github.com/johnstonmatt/lockin/commit/24b089a7105bdccdf38412c1986cb93a84c8b053))

## [1.7.0](https://github.com/johnstonmatt/lockin/compare/v1.6.0...v1.7.0) (2026-12-05)


### Features

* **work:** collapse only the outermost issues with Collapse All ([c3c6283](https://github.com/johnstonmatt/lockin/commit/c3c6283cb23d5f4d8861f29198be24b63e6fcb26))
* **work:** copy a work item's URL from its details ([2b7f7bf](https://github.com/johnstonmatt/lockin/commit/2b7f7bfc699ce3e0d3cd4df89052930d936b96c4))


### Documentation

* add work tracking to intro ([964f116](https://github.com/johnstonmatt/lockin/commit/964f11629085c9a7304a6274a3b3e17da70ab270))
* fix intro ([2b84d13](https://github.com/johnstonmatt/lockin/commit/2b84d13e47a49732d188778f41ee25d1cb5f34ee))

## [1.6.0](https://github.com/johnstonmatt/lockin/compare/v1.5.0...v1.6.0) (2026-12-05)


### Features

* choose how much break time a session earns per hour ([4c83c78](https://github.com/johnstonmatt/lockin/commit/4c83c781deda6c5bc01f6e3fce9ee9b6a8e5d62a))
* **work:** add Collapse All and Expand All controls ([012f629](https://github.com/johnstonmatt/lockin/commit/012f629f828acf78fe96e2a33ccdb288e06251e6))
* **work:** put the expand and collapse buttons after the Show switch ([2600df1](https://github.com/johnstonmatt/lockin/commit/2600df176179d7c195c8f5b105503b6515109338))


### Bug Fixes

* **build:** record the SDK version in locally built apps ([ed71e4a](https://github.com/johnstonmatt/lockin/commit/ed71e4a5f2f11a188bcba374f243d871a2cc1f29))
* **cli:** lock values shared with callbacks ([1aaf36f](https://github.com/johnstonmatt/lockin/commit/1aaf36fa9c892813726523fc43e39d657724fb4f))
* **cli:** show usage errors' own messages ([6964e3d](https://github.com/johnstonmatt/lockin/commit/6964e3d6a23a04fd6652f631c2364ffaf3beadfd))
* **session:** save phase changes before running hooks or changing blocking ([c856901](https://github.com/johnstonmatt/lockin/commit/c8569012f540afcea704bfd6d6856a77af65f06c))
* **storage:** report an unreadable sessions folder and retry failed deletions ([3ecc1fe](https://github.com/johnstonmatt/lockin/commit/3ecc1fe36baa941e5a23de5a654f9358fabfbc2c))


### Performance

* **work:** avoid repeated scans when sequencing and merging the work graph ([e8f2e27](https://github.com/johnstonmatt/lockin/commit/e8f2e2793963233c8ac04c7e0a53c235bd5060ef))


### Refactoring

* **session:** make session actions throw so the app and CLI share their rules ([cb8b3aa](https://github.com/johnstonmatt/lockin/commit/cb8b3aa481f97eb762bdac309cfbf4cc93210bd0))
* split Store, connections, storage and history views into files ([6ec88de](https://github.com/johnstonmatt/lockin/commit/6ec88deb18918d1f4e3f5dd467401cbc68a08c51))


### Documentation

* lead the README with what Lock In is for, with screenshots ([a1a1d56](https://github.com/johnstonmatt/lockin/commit/a1a1d56abfe8f64477706a61701b4b0e3f03e649))
* present download and build from source as alternative installs ([b2bc673](https://github.com/johnstonmatt/lockin/commit/b2bc67351c7cb0bb9b45e0a2fccf956f471404e6))
* **readme:** capture screenshots from the built app on sample data ([32c9d1c](https://github.com/johnstonmatt/lockin/commit/32c9d1cb33c68dfe89b1a90b2911acf594fb3ffc))
* refresh focus, distractions, and work view screenshots ([d5e3b42](https://github.com/johnstonmatt/lockin/commit/d5e3b429e99fe083114082299c3db459d64b852b))


### Build & Packaging

* remove setup-release.ts ([7dafefa](https://github.com/johnstonmatt/lockin/commit/7dafefa8d1ae8f679f87f3bf0699f3a0685a1dd3))

## [1.5.0](https://github.com/johnstonmatt/lockin/compare/v1.4.1...v1.5.0) (2026-12-05)


### Features

* add Refresh All to the Refresh menu ([e0a27c6](https://github.com/johnstonmatt/lockin/commit/e0a27c6abeae473ed66f779f8eb147cc92162900))


### Bug Fixes

* **import:** report rate limits as rate limits ([3194ee9](https://github.com/johnstonmatt/lockin/commit/3194ee9604a7e5d8bf654fff1dcc72a0fb3a6190))


### Performance

* **import:** fetch Linear issues and GitHub PRs concurrently ([62d529d](https://github.com/johnstonmatt/lockin/commit/62d529d17c42b1b320eb1987e107dafb2b74538c))

## [1.4.1](https://github.com/johnstonmatt/lockin/compare/v1.4.0...v1.4.1) (2026-12-01)


### Bug Fixes

* show closed PR badges in red ([47c4f4c](https://github.com/johnstonmatt/lockin/commit/47c4f4c2e80ecde0b13de9ad0c3f1fd5dd1da0b7))

## [1.4.0](https://github.com/johnstonmatt/lockin/compare/v1.3.0...v1.4.0) (2026-11-27)


### Features

* name each item in the Refresh menu ([f6b3764](https://github.com/johnstonmatt/lockin/commit/f6b3764c1f0c7ec894dc5ac54486474efb4bf8c0))
* show the Linear logo on Linear work ([08a2b7a](https://github.com/johnstonmatt/lockin/commit/08a2b7a26e784d9b9b21d75e7659c870807238dc))

## [1.3.0](https://github.com/johnstonmatt/lockin/compare/v1.2.4...v1.3.0) (2026-11-27)


### Features

* **cli:** import Linear issues and GitHub PRs with task add ([5451123](https://github.com/johnstonmatt/lockin/commit/54511234be847dae4e60b09069f108e88bfebfc1))


### Bug Fixes

* publish releases only after attaching the notarized app ([84b1427](https://github.com/johnstonmatt/lockin/commit/84b142799ac8df496fb72db9cb22a673f4aa2290))


### Refactoring

* unify task editing and updates across the app and CLI ([9f9794a](https://github.com/johnstonmatt/lockin/commit/9f9794a5ad3acdc86822a241d2ebf52884c6038c))

## [1.2.4](https://github.com/johnstonmatt/lockin/compare/v1.2.3...v1.2.4) (2026-11-27)


### Bug Fixes

* restart the app after in-app updates ([2d97ef9](https://github.com/johnstonmatt/lockin/commit/2d97ef9764aa8d932814444a4e6d15304e1532f1))

## [1.2.3](https://github.com/johnstonmatt/lockin/compare/v1.2.2...v1.2.3) (2026-11-27)


### Bug Fixes

* refresh saved work when adding it to a session ([6116048](https://github.com/johnstonmatt/lockin/commit/6116048b3b9a11aeaca3b6b8eebc523c2827104b))

## [1.2.2](https://github.com/johnstonmatt/lockin/compare/v1.2.1...v1.2.2) (2026-11-27)


### Bug Fixes

* allow sessions to start before choosing work ([6997d66](https://github.com/johnstonmatt/lockin/commit/6997d664b5d0984fb11eac3a60fe8fe2bea04f11))

## [1.2.1](https://github.com/johnstonmatt/lockin/compare/v1.2.0...v1.2.1) (2026-11-26)


### Bug Fixes

* mark mergeable unstable PRs ready when required checks pass ([5618913](https://github.com/johnstonmatt/lockin/commit/5618913fa4d1bdc0edac52d45a7a7a4cf7d7f612))


### Documentation

* move development and release instructions to CONTRIBUTING.md ([c574e11](https://github.com/johnstonmatt/lockin/commit/c574e1158184223710f0afaa2be1e7ac7ccc72bf))
* reorganize README around setup and daily use ([7fa113a](https://github.com/johnstonmatt/lockin/commit/7fa113a25cc46b5cf4017dbf494c2a7643f96517))

## [1.2.0](https://github.com/johnstonmatt/lockin/compare/v1.1.0...v1.2.0) (2026-11-26)


### Features

* **work:** add persistent source-owned graphs and provider imports ([1cd86d4](https://github.com/johnstonmatt/lockin/commit/1cd86d484fe227c9ec41eeb79557f9545788867f))
* **work:** integrate focused session selections and unified entry form ([e62f26b](https://github.com/johnstonmatt/lockin/commit/e62f26b05c7a64e731c9078049f3da2a3026487e))
* **work:** render dependency graphs and nested work lists ([895b048](https://github.com/johnstonmatt/lockin/commit/895b0480960035f3108929b10e9041354e7ac05f))


### Refactoring

* remove unused task form and link badge views ([4c464cb](https://github.com/johnstonmatt/lockin/commit/4c464cb7324b7f67833c14923c06e29ce1e3dc7a))
* remove unused task link labels ([676d530](https://github.com/johnstonmatt/lockin/commit/676d530ab74a31d6d044e0ea5a063e97c469f35e))
* **work:** compute graph reachability from adjacency maps ([b3b2c24](https://github.com/johnstonmatt/lockin/commit/b3b2c24a3c016c4222df5de1954a683ea9f02ea7))
* **work:** derive session context and region summaries once per presentation ([8ded1c4](https://github.com/johnstonmatt/lockin/commit/8ded1c41e0875636d01e7605bf36a5e8955512b3))
* **work:** match duplicate work with one predicate ([7362611](https://github.com/johnstonmatt/lockin/commit/736261153853b780a52c63d4e3975c782aabbef8))
* **work:** remove task-level dependency sequencing ([9f81617](https://github.com/johnstonmatt/lockin/commit/9f81617e9227f6d92e21619433d2c4ee0bda1e22))
* **work:** share layout and routing helpers ([144fbaa](https://github.com/johnstonmatt/lockin/commit/144fbaa20030f79d2563ae216228734fd85196f4))
* **work:** type work display status and share PR node IDs ([7b436e9](https://github.com/johnstonmatt/lockin/commit/7b436e90f88c1c41176161f6043f5d6f60f3b557))


### Documentation

* **work:** describe source-owned graphs and session workflows ([db94659](https://github.com/johnstonmatt/lockin/commit/db94659d18bcf0ad659ed71c15d8c1735d75c4fb))

## [1.1.0](https://github.com/johnstonmatt/lockin/compare/v1.0.0...v1.1.0) (2026-11-17)


### Features

* add check for updates controls to the app ([8fd7e7e](https://github.com/johnstonmatt/lockin/commit/8fd7e7e101c11371d9b61865cb07381e01b49033))
* add Return submission and Escape cancellation to session dialogs ([fc0189d](https://github.com/johnstonmatt/lockin/commit/fc0189d2ca6c4c154be81369c883b2b1ba69b984))

## [1.0.0](https://github.com/johnstonmatt/lockin/compare/v0.4.0...v1.0.0) (2026-11-04)


### Features

* migrate journals to schema-defined JSON files and add session events ([75b81f4](https://github.com/johnstonmatt/lockin/commit/75b81f41b5271b6a9ee5bd51cf725bb8cd85d6b1))
* show session events in timelines and CLI status ([c550f1c](https://github.com/johnstonmatt/lockin/commit/c550f1cc94da577948ca576056b4f98afc0b8156))


### Refactoring

* consolidate shared session, workflow, and CLI helpers ([c84c23b](https://github.com/johnstonmatt/lockin/commit/c84c23bdd93f95daf7ac4090371d8ee95ad3402d))


### Documentation

* correct README architecture and hooks notes, explain release versioning ([6d02af0](https://github.com/johnstonmatt/lockin/commit/6d02af09cf8453330577cf732bd4985db3cd5ae2))

## [0.4.0](https://github.com/johnstonmatt/lockin/compare/v0.3.0...v0.4.0) (2026-11-04)


### Features

* add an Install CLI button to Settings ([b471c1c](https://github.com/johnstonmatt/lockin/commit/b471c1ccba8ad1409b541bc85522bcdd28e8cea2))
* add the lockin command line tool ([892a2d0](https://github.com/johnstonmatt/lockin/commit/892a2d0b07972eb6527a141db9e1221df0943ace))
* resume automatically when the Mac wakes ([fbaf1af](https://github.com/johnstonmatt/lockin/commit/fbaf1af157f9b5445489b947a91c6bbb898aac02))


### Refactoring

* rename Insights to History ([84bf9e1](https://github.com/johnstonmatt/lockin/commit/84bf9e18ea3a0be9eb82da0fa5de5a9a3bb85dd0))


### Documentation

* remove Focus comparisons and clarify release token permissions ([1586207](https://github.com/johnstonmatt/lockin/commit/1586207ea5e160d3a3b90cd5c071ae8423a3bb7d))

## [0.3.0](https://github.com/johnstonmatt/lockin/compare/v0.2.0...v0.3.0) (2026-11-03)


### Features

* allow toggling task completion during active sessions ([1dee525](https://github.com/johnstonmatt/lockin/commit/1dee525f443614012f94115774d78677ff77d7cd))
* track overtime after work targets and allow explicit session completion ([b20596e](https://github.com/johnstonmatt/lockin/commit/b20596ebc3b9ba9518634c4e3e33b6add5ade00d))


### Refactoring

* remove scheduling and legacy records, streamline task forms and journal persistence ([bb1d4af](https://github.com/johnstonmatt/lockin/commit/bb1d4af5581ef8c0e4fcda46d814ca4b6f8d516e))

## [0.2.0](https://github.com/johnstonmatt/lockin/compare/v0.1.0...v0.2.0) (2026-11-03)


### Features

* allow deleting tasks during active sessions ([586a93d](https://github.com/johnstonmatt/lockin/commit/586a93d63ee71aa2472093c14ab89a012b4ecda5))
* support general task links and pointing-hand button cursors ([06c0f8d](https://github.com/johnstonmatt/lockin/commit/06c0f8d07325eee0e6cbcfe85fc04a242307c046))

## 0.1.0 (2026-11-03)


### Features

* add native macOS focus app with distraction blocking, session journals, and insights ([fce91f9](https://github.com/johnstonmatt/lockin/commit/fce91f9b93e92aae75bd016940ed4861bca5ea55))
* allow adding tasks during active sessions ([d502802](https://github.com/johnstonmatt/lockin/commit/d502802110a4439734348a9546b5c60fa9697d75))
* first release ([73cc8b4](https://github.com/johnstonmatt/lockin/commit/73cc8b4033a54b7f90113b29ccc5acbb88cbefa4))
* **release:** prepare first signed macos release ([7018aaa](https://github.com/johnstonmatt/lockin/commit/7018aaa29f01ee750786cb0db34635c593446fdc))
* resume sessions after updates, edit active tasks, and return to blocked URLs on refresh ([14ef00c](https://github.com/johnstonmatt/lockin/commit/14ef00c654e77b4d67e9a4c042feb95118e23a36))
* **ui:** unify text input styling with focus and validation rings ([001d5a4](https://github.com/johnstonmatt/lockin/commit/001d5a490337587b3cbc3103296eb144d52e9a9c))


### Refactoring

* centralize session timing in WorkLog and remove legacy modes ([3c414c9](https://github.com/johnstonmatt/lockin/commit/3c414c98b465a5d925149738896557d884aca24f))
