# Clean Architecture Design Guide

This document outlines the architectural principles and naming conventions for designing new features and components within our application ecosystem, following Robert Martin's Clean Architecture principles.

## Architecture Overview

Our system follows Clean Architecture with four primary layers, each with distinct responsibilities and dependency rules. Dependencies always point inward - outer layers depend on inner layers, never the reverse.

```
┌─────────────────────────────────────────────┐
│              Frameworks & Drivers           │  ← External Layer
│  (Web, DB, UI, External APIs)              │
├─────────────────────────────────────────────┤
│           Interface Adapters                │  ← Interface Layer  
│  (Controllers, Gateways, Presenters)       │
├─────────────────────────────────────────────┤
│            Application Business Rules       │  ← Application Layer
│  (Use Cases, Interactors)                  │
├─────────────────────────────────────────────┤
│           Enterprise Business Rules         │  ← Domain Layer
│  (Entities, Value Objects, Domain Services) │
└─────────────────────────────────────────────┘
```

## Layer Definitions & Naming Conventions

### 1. Domain Layer (Enterprise Business Rules)
**Purpose**: Contains the core business logic that is independent of any external concerns.

**Components & Naming**:
- **Entities**: Core business objects with intrinsic identity
  - Naming: `{BusinessConcept}Entity` (e.g., `UserEntity`, `ChatEntity`)
  - Location: `src/domain/entities/`
  
- **Value Objects**: Immutable objects that describe aspects of the domain
  - Naming: `{Concept}Value` (e.g., `EmailValue`, `TokenLimitValue`)
  - Location: `src/domain/values/`
  
- **Domain Services**: Business logic that doesn't naturally fit within entities
  - Naming: `{Purpose}DomainService` (e.g., `TokenValidationDomainService`)
  - Location: `src/domain/services/`
  
- **Domain Events**: Events that occur within the domain
  - Naming: `{Event}DomainEvent` (e.g., `UserRegisteredDomainEvent`)
  - Location: `src/domain/events/`

**Key Principles**:
- No dependencies on outer layers
- Contains pure business logic
- Framework and technology agnostic

### 2. Application Layer (Application Business Rules)
**Purpose**: Orchestrates domain objects to fulfill specific use cases and application workflows.

**Components & Naming**:
- **Use Cases/Interactors**: Specific application operations
  - Naming: `{Action}{Entity}UseCase` (e.g., `CreateUserUseCase`, `SendMessageUseCase`)
  - Location: `src/application/usecases/`
  
- **Application Services**: Coordinate multiple use cases or handle cross-cutting concerns
  - Naming: `{Purpose}ApplicationService` (e.g., `AuthenticationApplicationService`)
  - Location: `src/application/services/`
  
- **DTOs (Data Transfer Objects)**: Objects for transferring data between layers
  - Naming: `{Purpose}DTO` (e.g., `CreateUserDTO`, `ChatMessageDTO`)
  - Location: `src/application/dto/`
  
- **Repository Interfaces**: Abstractions for data persistence
  - Naming: `{Entity}Repository` (e.g., `UserRepository`, `ChatRepository`)
  - Location: `src/application/repositories/`
  
- **External Service Interfaces**: Abstractions for external services
  - Naming: `{Service}Gateway` (e.g., `EmailGateway`, `PaymentGateway`)
  - Location: `src/application/gateways/`

**Key Principles**:
- Depends only on domain layer
- Defines interfaces that outer layers implement
- Contains application-specific business rules

### 3. Interface Adapters Layer
**Purpose**: Converts data between the application layer and external systems (web, database, etc.).

**Components & Naming**:
- **Controllers**: Handle HTTP requests and responses
  - Naming: `{Entity}{Action}Controller` (e.g., `UserRegistrationController`, `ChatMessageController`)
  - Location: `src/interface/controllers/`
  
- **Repository Implementations**: Concrete implementations of repository interfaces
  - Naming: `{Technology}{Entity}Repository` (e.g., `PostgresUserRepository`, `RedisSessionRepository`)
  - Location: `src/interface/repositories/`
  
- **Gateway Implementations**: Concrete implementations of external service interfaces
  - Naming: `{Service}{Technology}Gateway` (e.g., `EmailSendGridGateway`, `PaymentStripeGateway`)
  - Location: `src/interface/gateways/`
  
- **Presenters**: Format data for specific output formats
  - Naming: `{Format}{Purpose}Presenter` (e.g., `JsonUserPresenter`, `CsvReportPresenter`)
  - Location: `src/interface/presenters/`
  
- **Middleware**: Cross-cutting concerns for the interface layer
  - Naming: `{Purpose}Middleware` (e.g., `AuthenticationMiddleware`, `RateLimitMiddleware`)
  - Location: `src/interface/middleware/`

**Key Principles**:
- Converts between external formats and internal application formats
- Implements interfaces defined in application layer
- Depends on application layer

### 4. Frameworks & Drivers Layer (External)
**Purpose**: Contains all external tools, frameworks, and drivers.

**Components & Naming**:
- **Database Configurations**: Database setup and migrations
  - Location: `src/infrastructure/database/`
  - Naming: Follow framework conventions
  
- **Web Framework Configuration**: Express, FastAPI, etc. setup
  - Location: `src/infrastructure/web/`
  
- **External Integrations**: Third-party service configurations
  - Location: `src/infrastructure/integrations/`
  
- **Configuration**: Application configuration and environment setup
  - Location: `src/infrastructure/config/`

**Key Principles**:
- Framework-specific code lives here
- Minimal business logic
- Depends on interface adapters layer

## Feature Development Process

When designing a new feature, consider each layer systematically:

### 1. Start with Domain (Inside-Out)
- What are the core business entities?
- What business rules and constraints exist?
- What domain events might occur?

### 2. Define Application Layer
- What use cases need to be supported?
- What data needs to flow between layers?
- What external dependencies are needed?

### 3. Design Interface Adapters
- How will external systems interact with our application?
- What data transformations are needed?
- What presentation formats are required?

### 4. Implement Infrastructure
- Which frameworks and tools will be used?
- How will external services be integrated?
- What configuration is needed?

## Directory Structure Template

```
src/
├── domain/
│   ├── entities/
│   ├── values/
│   ├── services/
│   └── events/
├── application/
│   ├── usecases/
│   ├── services/
│   ├── dto/
│   ├── repositories/
│   └── gateways/
├── interface/
│   ├── controllers/
│   ├── repositories/
│   ├── gateways/
│   ├── presenters/
│   └── middleware/
└── infrastructure/
    ├── database/
    ├── web/
    ├── integrations/
    └── config/
```

## Testing Strategy by Layer

- **Domain Layer**: Unit tests focusing on business logic
- **Application Layer**: Integration tests for use cases and application services
- **Interface Layer**: Integration tests for adapters and API endpoints
- **Infrastructure Layer**: End-to-end tests and integration tests with external systems

## Example: User Registration Feature

```
Domain Layer:
- UserEntity (src/domain/entities/UserEntity.ts)
- EmailValue (src/domain/values/EmailValue.ts)
- UserRegisteredDomainEvent (src/domain/events/UserRegisteredDomainEvent.ts)

Application Layer:
- RegisterUserUseCase (src/application/usecases/RegisterUserUseCase.ts)
- CreateUserDTO (src/application/dto/CreateUserDTO.ts)
- UserRepository interface (src/application/repositories/UserRepository.ts)
- EmailGateway interface (src/application/gateways/EmailGateway.ts)

Interface Layer:
- UserRegistrationController (src/interface/controllers/UserRegistrationController.ts)
- PostgresUserRepository (src/interface/repositories/PostgresUserRepository.ts)
- EmailSendGridGateway (src/interface/gateways/EmailSendGridGateway.ts)

Infrastructure Layer:
- Database migrations, web server configuration, SendGrid API setup
```

This architecture ensures maintainability, testability, and flexibility while maintaining clear separation of concerns across all layers of the application.