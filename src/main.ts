import express from 'express';
import cors from 'cors';
import * as bodyParser from 'body-parser';
import routes from './app/routes/routes';
import HttpException from './app/models/http-exception.model';

const app = express();
const metricsStartedAt = Date.now();
const httpRequests = new Map<string, number>();

function incrementHttpRequest(method: string, route: string, status: number): void {
  const labels = `method="${method}",route="${route}",status="${status}"`;
  httpRequests.set(labels, (httpRequests.get(labels) || 0) + 1);
}

function renderMetrics(): string {
  const lines = [
    '# HELP realworld_http_requests_total Total HTTP requests handled by the RealWorld API.',
    '# TYPE realworld_http_requests_total counter',
  ];

  for (const [labels, value] of httpRequests.entries()) {
    lines.push(`realworld_http_requests_total{${labels}} ${value}`);
  }

  lines.push('# HELP realworld_app_uptime_seconds Time since the RealWorld API process started.');
  lines.push('# TYPE realworld_app_uptime_seconds gauge');
  lines.push(`realworld_app_uptime_seconds ${Math.floor((Date.now() - metricsStartedAt) / 1000)}`);

  return `${lines.join('\n')}\n`;
}

/**
 * App Configuration
 */

app.use(cors());
app.use(bodyParser.json());
app.use(bodyParser.urlencoded({ extended: true }));
app.get('/metrics', (req: express.Request, res: express.Response) => {
  res.type('text/plain; version=0.0.4; charset=utf-8');
  res.send(renderMetrics());
});
app.use((req: express.Request, res: express.Response, next: express.NextFunction) => {
  const startedAt = Date.now();

  res.on('finish', () => {
    const durationMs = Date.now() - startedAt;
    const level = res.statusCode >= 500 ? 'error' : res.statusCode >= 400 ? 'warn' : 'info';
    const route = req.route?.path?.toString() || req.path;

    incrementHttpRequest(req.method, route, res.statusCode);

    console.log(
      JSON.stringify({
        level,
        event: 'http_request',
        method: req.method,
        path: req.originalUrl,
        status: res.statusCode,
        duration_ms: durationMs,
        ip: req.ip,
      }),
    );
  });

  next();
});
app.use(routes);

// Serves images
app.use(express.static(__dirname + '/assets'));

app.get('/', (req: express.Request, res: express.Response) => {
  res.json({ status: 'API is running on /api' });
});

/* eslint-disable */
app.use(
  (
    err: Error | HttpException,
    req: express.Request,
    res: express.Response,
    next: express.NextFunction,
  ) => {
    // @ts-ignore
    if (err && err.name === 'UnauthorizedError') {
      return res.status(401).json({
        status: 'error',
        message: 'missing authorization credentials',
      });
      // @ts-ignore
    } else if (err && err.errorCode) {
      // @ts-ignore
      res.status(err.errorCode).json(err.message);
    } else if (err) {
      console.error(
        JSON.stringify({
          level: 'error',
          event: 'unhandled_error',
          method: req.method,
          path: req.originalUrl,
          message: err.message,
        }),
      );
      res.status(500).json(err.message);
    }
  },
);

/**
 * Server activation
 */

const PORT = process.env.PORT || 3000;

app.listen(PORT, () => {
  console.info(`server up on port ${PORT}`);
});
