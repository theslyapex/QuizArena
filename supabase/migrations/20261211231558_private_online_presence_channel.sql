create policy "authenticated players can join online presence"
on realtime.messages
for select
to authenticated
using (realtime.topic() = 'quiz-arena:online');

create policy "authenticated players can publish online presence"
on realtime.messages
for insert
to authenticated
with check (realtime.topic() = 'quiz-arena:online');
